# Prompt-To-Game HTTP server (Janet all-the-way).
# Usage: janet server.janet <port>

(use http)
(use router)
(use store)
(use generator)
# generator.janet exports generate-game (renamed to avoid shadowing Janet's core 'generate' macro)

# --- static file serving ---

(defn- mime-for [path]
  (cond
    (string/has-suffix? ".html" path) "text/html; charset=utf-8"
    (string/has-suffix? ".css" path)  "text/css; charset=utf-8"
    (string/has-suffix? ".js" path)   "application/javascript; charset=utf-8"
    (string/has-suffix? ".json" path) "application/json; charset=utf-8"
    (string/has-suffix? ".svg" path)  "image/svg+xml"
    (string/has-suffix? ".png" path)  "image/png"
    (string/has-suffix? ".ico" path)  "image/x-icon"
    (string/has-suffix? ".wasm" path) "application/wasm"
    (string/has-suffix? ".janet" path) "text/plain; charset=utf-8"
    1 "application/octet-stream"))

# slurp raw bytes from a file
(defn- slurp-bytes? [path]
  (def f (file/open path :rb))
  (when f
    (def b (file/read f :all))
    (file/close f)
    b))

(defn- serve-static-body [stream root-path]
  # URL paths always start with /; use directly. Guard against "//" collapse issues.
  (var rel (if (string/has-prefix? "/" root-path)
              root-path
              (string "/" root-path)))
  # map trailing slash to index.html (the directory itself is not a file)
  (when (or (= rel "/") (string/has-suffix? "/" rel))
    (set rel (string/join [rel "index.html"])))
  # prevent path traversal
  (if (string/find ".." rel)
    (error-response stream 400 "bad path")
    (do
      (def full (string (or (os/getenv "PROJECT_ROOT") (os/cwd)) "/web" rel))
      (def stat (os/stat full :mode))
      (if (and stat (= :file stat))
        (do
          # A Janet buffer IS a string-like type — push it straight into the
          # response buffer. Do NOT run it through string/from-bytes (that cfn
          # takes integer byte-values as varargs and would choke on a buffer).
          (def bytes (slurp-bytes? full))
          (render-response stream
            {:status 200
             :headers {"content-type" (mime-for full)
                       "cache-control" "public, max-age=300"}
             :body bytes}))
        (error-response stream 404 (string "not found: " rel))))))

(defn serve-static [stream root-path]
  (serve-static-body stream root-path))

# --- API routes ---

(defn- health [stream &opt req]
  # NOTE: do NOT use (dyn :templates) here — the accept-loop runs handlers in
  # other fibers where main's setdyn is not visible. Reference module vars directly.
  # (dyn :janet/version) is not reliably set in all Janet builds; accept "Janet"
  # on its own as a harmless fallback.
  (json-response stream
    {:status "ok"
     :service "prompt-to-game"
     :janet (or (dyn :janet/version) "Janet")
     :llm (llm-available?)
     :templates (length templates)
     :generated (length generated)}))

(defn- api-list-templates [stream req]
  (def q (get-in req [:query "q"]))
  (def ts (list-templates q))
  (json-response stream
    {:templates ts
     :count (length ts)}))

(defn- api-get-template [stream req]
  (def params (req :params))
  (def t (get-template (params :id)))
  (if t
    (json-response stream {:template t})
    (error-response stream 404 "unknown template")))

(defn- parse-query [path]
  (def q (string/split "?" path))
  (def params @{})
  (when (> (length q) 1)
    (each p (string/split "&" (in q 1))
      (def kv (string/split "=" p 2))
      (when (= 2 (length kv))
        (put params (in kv 0) (or (in kv 1) "")))))
  [(in q 0) params])

# Read the prompt from the request body. The body IS the prompt text.
# (Janet ships no JSON parser in core; the HTTP client sends plain text.)
(defn- read-prompt [req]
  (def body (req :body))
  (when body (string/trim body)))

(defn- ensure-dir [path]
  # os/mkdir does not create parents; walk and create each segment.
  (def parts (string/split "/" path))
  (var acc "")
  (each p parts
    (set acc (string acc (if (empty? p) "" (string "/" p))))
    (when (not (empty? acc))
      (when (not (os/stat acc :mode))
        (os/mkdir acc)))))

# prompt -> game generation endpoint
(defn- api-generate [stream req]
  (def user-prompt (read-prompt req))
  (if (or (nil? user-prompt) (empty? (string/trim user-prompt)))
    (error-response stream 400 "missing prompt (send raw text or JSON {\"prompt\": ...})")
    (do
      (def game (generate-game user-prompt))
      (def rec (add-generated
                 {:prompt user-prompt
                  :template (game :template)
                  :template-name (game :template-name)
                  :params (game :params)
                  :enhanced (game :enhanced)}))
      # write generated source to disk under builds/ (if a template file resolved)
      (def out-dir (string (or (os/getenv "PROJECT_ROOT") (os/cwd)) "/builds/" (rec :id)))
      (ensure-dir out-dir)
      # The template source opens with (use ../_raylib); from builds/<id>/ that
      # resolves to builds/_raylib.janet. Copy the shared FFI module there once.
      (def builds-root (string (or (os/getenv "PROJECT_ROOT") (os/cwd)) "/builds"))
      (def raylib-dest (string builds-root "/_raylib.janet"))
      (when (not (os/stat raylib-dest :mode))
        (def raylib-src (string (or (os/getenv "PROJECT_ROOT") (os/cwd)) "/games/_raylib.janet"))
        (spit raylib-dest (slurp raylib-src)))
      (def src-path (string out-dir "/game.janet"))
      (if (game :source)
        (do
          (spit src-path (game :source))
          (update-generated (rec :id)
            (fn [r] (put r :status "ready")
                      (put r :source-path src-path)
                      r)))
        (update-generated (rec :id)
          (fn [r] (put r :status "pending-template")
                    (put r :source-path nil)
                    r)))
      (json-response stream
        {:id (rec :id)
         :prompt user-prompt
         :template (game :template)
         :template-name (game :template-name)
         :params (game :params)
         :matched-genres (game :matched-genres)
         :matched-mechanics (game :matched-mechanics)
         :enhanced (game :enhanced)
         :source-path src-path
         :build {:native (string out-dir "/game")
                 :web (string out-dir "/game.html")}
         :size-limit-mb 30}
        201))))

(defn- strip-source [g]
  (def t @{})
  (eachk k g
    (when (not= k :source)
      (put t k (in g k))))
  t)

(defn- api-get-generated [stream req]
  (def params (req :params))
  (def g (get-generated (params :id)))
  (if g
    (json-response stream {:game (strip-source g)})
    (error-response stream 404 "unknown game")))

(defn- api-list-generated [stream &opt req]
  (json-response stream
    {:games (seq [g :in (list-generated)] (strip-source g))}))

(defn- api-source [stream req]
  (def params (req :params))
  (def g (get-generated (params :id)))
  (if (nil? g)
    (error-response stream 404 "unknown game")
    (if (not= "ready" (g :status))
      # source not written yet (template file missing / still pending)
      (error-response stream 409 (string "source not available yet (status: " (g :status) ")"))
      (render-response stream
        {:status 200
         :headers {"content-type" "text/plain; charset=utf-8"}
         :body (or (g :source) (slurp-bytes? (g :source-path)) "")}))))

# --- route table ---

(def routes
  [[:get  "/api/health"      health]
   [:get  "/api/templates"   api-list-templates]
   [:get  "/api/templates/:id" api-get-template]
   [:post "/api/generate"    api-generate]
   [:get  "/api/games"       api-list-generated]
   [:get  "/api/games/:id"   api-get-generated]
   [:get  "/api/games/:id/source" api-source]])

# --- connection handler ---

(defn handle-connection [stream]
  (try
    (do
      (def req (read-request stream))
      (when req
        # Parse query string and route against the CLEAN path (no query).
        # If we route against (req :path) which still has "?q=...", every
        # request with a query string 404s because the router treats the
        # query string as part of the last path segment.
        (def [path-clean query] (parse-query (req :path)))
        (put req :query query)
        (put req :path path-clean)
        (def matched (any-route routes (req :method) path-clean))
        (if matched
          (do
            (def [handler params] matched)
            (when params (put req :params params))
            (handler stream req))
          # not an API route -> try static
          (if (= (req :method) :get)
            (serve-static stream (req :path))
            (error-response stream 404 "not found")))))
    ([e]
      (try (error-response stream 500 (string "internal: " e))
           ([_] nil)))))

# --- main ---

(defn main [_ port-raw & args]
  (def port (or (scan-number port-raw) 8080))
  # project-root is read from the PROJECT_ROOT env var (process-global) directly
  # by the handlers — do NOT setdyn it, dyn is fiber-local and the accept-loop
  # runs handlers in fibers that would see nil.
  (def project-root (or (os/getenv "PROJECT_ROOT") (os/cwd)))

  (printf "prompt-to-game listening on http://127.0.0.1:%d" port)
  (printf "  project root: %s" project-root)
  (printf "  LLM enrichment: %s" (if (llm-available?) "on" "off (set JANETGEN_LLM_API_KEY)"))
  (printf "  templates: %d" (length templates))

  (def server (net/listen "127.0.0.1" port))
  (net/accept-loop server handle-connection))
