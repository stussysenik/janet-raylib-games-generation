# Tiny method+path router. Routes are [method path-pattern handler].
# Path-pattern is a string with optional :param segments.

(defn- split-path [p]
  (array/slice (string/split "/" p) 1))

(defn- match-route [method path pattern]
  (def pparts (split-path path))
  (def patparts (split-path pattern))
  (when (= (length pparts) (length patparts))
    (def params @{})
    (var ok true)
    (loop [i :range [0 (length patparts)]]
      (def pat (in patparts i))
      (def val (in pparts i))
      (if (string/has-prefix? ":" pat)
        # Store capture under a KEYWORD key so handlers can write (params :id).
        (put params (keyword (string/slice pat 1)) val)
        (unless (= pat val)
          (set ok false)
          (break))))
    (when ok params)))

(defn route [routes method path]
  # NOTE: Janet `break` does NOT return a value — it only exits the loop.
  # Capture the match via a mutable var instead.
  (var found nil)
  (each [m pattern handler] routes
    (when (and (nil? found) (= m method))
      (def params (match-route method path pattern))
      (when params
        (set found [handler params]))))
  found)

(defn any-route [routes method path]
  "Like route but also tries GET for HEAD etc. Returns [handler params] or nil."
  (or (route routes method path)
      (route routes :any path)))
