# HTTP primitives for the prompt-to-game service.
# PEG-based request parsing + response serialization over Janet streams.

# --- small utilities ---

(defn- buffer->string [buf]
  (string/from-bytes buf))

(defn- str-buf [s]
  (def b (buffer))
  (buffer/push-string b s)
  b)

# --- request parsing ---
#
# Janet PEG lessons learned:
#   - Write patterns as QUOTED GRAMMAR MAPS: (peg/compile (quote {:main ...})).
#   - range takes a 2-char STRING: (range "AZ") = bytes A..Z.
#   - `some` does NOT auto-capture; wrap in (capture ...) to emit a value.
#   - Choice is PREFIX: (choice "0" "1"), NOT infix ("0" | "1").
#   - if-not needs 2 args: (if-not (set " ") 1) = "one byte if not space".
#   - Do NOT put a bare tuple (e.g. (choice ...)) as a map rule VALUE - the reader
#     splices it. Inline such forms directly in :main instead.

# NOTE: these PEGs match a PREFIX. The request/head lines are already split
# on "\r\n" before matching, so there is NO trailing \r\n to consume — and
# including one in the grammar makes every match fail.
(def request-line-peg
  (peg/compile (quote {:main (* (capture (some (range "AZ")))
                              " "
                              (capture (some (if-not (set " ") 1)))
                              " "
                              "HTTP/1."
                              (choice "0" "1"))})))

(def header-line-peg
  (peg/compile (quote {:main (* (capture (some (if-not (set ":\r") 1)))
                              ":"
                              (opt " ")
                              (capture (some (if-not (set "\r") 1))))})))

(defn parse-request-line [first-line]
  (def m (peg/match request-line-peg first-line))
  (when (nil? m)
    (error (string "bad request line: " (string/slice first-line 0 (min 80 (length first-line))))))
  # Return a TABLE, not a struct — callers (server.janet) put :query/:params on it,
  # and Janet put only works on array/table/buffer.
  @{:method (keyword (string/ascii-lower (get m 0)))
    :path (get m 1)})

(defn parse-headers [header-lines]
  (seq [line :in header-lines]
    (def m (peg/match header-line-peg line))
    (when m
      [(string/ascii-lower (string/trim (get m 0)))
       (string/trim (get m 1))])))

# Socket streams (from net/accept-loop) do NOT support file/read :line.
# They use net/read + net/write. We read chunks into a buffer and scan for
# the \r\n\r\n header terminator, then parse the accumulated bytes.

# Read one full request from a socket stream.
# Returns nil on EOF / client close.
# Returns a map: {:method :path :headers <table> :body <string>}
(defn read-request [stream]
  (def accum (buffer))
  (var header-end nil)
  (var done false)
  (while (and (< (length accum) 65536) (nil? header-end) (not done))
    (def chunk (net/read stream 4096))
    (if (or (nil? chunk) (empty? chunk))
      (set done true)
      (do
        (buffer/push accum chunk)
        (def s (string/find "\r\n\r\n" accum))
        (when s (set header-end s)))))
  (if (or (empty? accum) (nil? header-end))
    nil
    (do
      # Split header block from any body bytes already read.
      (def header-len (+ header-end 4))
      (def header-bytes (string/slice accum 0 header-len))
      (def body-bytes (if (> (length accum) header-len)
                         (string/slice accum header-len (length accum))
                         ""))
      (def header-str (string/trim (string header-bytes)))
      # First line is the request line; rest are headers.
      (def lines (string/split "\r\n" header-str))
      (def req (parse-request-line (in lines 0)))
      (def header-lines (array/slice lines 1))
      (def headers @{})
      (each [k v] (parse-headers header-lines)
        (put headers k v))
      (def cl (headers "content-length"))
      (def body
        (when cl
          (def n (scan-number cl))
          (when (and n (> n 0))
            (def have (length body-bytes))
            (if (>= have n)
              (string (string/slice body-bytes 0 n))
              # Need more bytes - read the remaining.
              (do
                (def need (- n have))
                (def extra (net/read stream need))
                (string body-bytes extra))))))
      (put req :headers headers)
      (put req :body (or body ""))
      req)))

# --- response building ---

(def *status-names*
  {200 "OK" 201 "Created" 204 "No Content"
   301 "Moved" 302 "Found"
   400 "Bad Request" 404 "Not Found" 405 "Method Not Allowed"
   500 "Internal Server Error"})

(defn- status-line [status]
  (string "HTTP/1.1 " status " " (get *status-names* status "Unknown") "\r\n"))

(defn render-response
  "Serialize a response map to the stream.
   response: {:status int :headers table :body string}"
  [stream {:status status :headers headers :body body}]
  (default headers {})
  (default body "")
  # Coerce headers to a Janet table — callers pass struct literals, and put
  # only works on array/table/buffer.
  (def headers-t
    (if (= :table (type headers))
      headers
      (do (def t @{}) (eachk k headers (put t k (in headers k))) t)))
  (def blen (length body))
  (put headers-t "content-length" (string blen))
  (put headers-t "connection" "close")
  (def out (buffer))
  (buffer/push out (status-line status))
  (eachk k headers-t
    (buffer/push out k ": " (get headers-t k) "\r\n"))
  (buffer/push out "\r\n")
  (when (> blen 0)
    (buffer/push out body))
  (net/write stream out))

# --- body helpers (JSON via marshal/print style) ---

# Minimal JSON encoder (no janet json module dependency for encoding).
(defn- json-escape [s]
  (string/replace-all "\"" "\\\""
    (string/replace-all "\n" "\\n"
      (string/replace-all "\r" "\\r"
        (string/replace-all "\t" "\\t" s)))))

(defn to-json
  "Best-effort Janet->JSON encoder for the shapes we emit."
  (v)
  (def t (type v))
    (cond
      (= t :nil) "null"
      (= t :boolean) (if v "true" "false")
      (= t :number) (string v)
      (= t :string) (string "\"" (json-escape v) "\"")
      (= t :keyword) (string "\"" (json-escape (string v)) "\"")
      (= t :symbol) (string "\"" (json-escape (string v)) "\"")
      (= t :array) (string "[" (string/join (seq [x :in v] (to-json x)) ",") "]")
      (= t :tuple) (string "[" (string/join (seq [x :in v] (to-json x)) ",") "]")
      (= t :table) (string "{" (string/join (seq [[k val] :pairs v]
                                (string (to-json (string k)) ":" (to-json val))) ",") "}")
      (= t :struct) (string "{" (string/join (seq [[k val] :pairs v]
                                 (string (to-json (string k)) ":" (to-json val))) ",") "}")
      1 (string "\"" (json-escape (describe v)) "\"")))

(defn json-response
  "Send a 200 JSON response."
  [stream body-obj &opt status]
  (default status 200)
  (render-response stream
    {:status status
     :headers {"content-type" "application/json; charset=utf-8"
               "access-control-allow-origin" "*"}
     :body (to-json body-obj)}))

(defn error-response [stream status msg]
  (json-response stream {:error msg} status))
