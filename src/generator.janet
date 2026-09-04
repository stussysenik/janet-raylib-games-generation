# Prompt-to-game generator (hybrid).
#
# Layer 1 (always on): template selection + deterministic parameterization from
# the natural-language prompt. No external service required.
#
# Layer 2 (optional): when JANETGEN_LLM_API_KEY is set, ask an LLM to enrich the
# generated Janet/Raylib source with prompt-specific behavior and polish.

(use store)

# --- keyword extraction from a prompt ---

(def- genre-keywords
  {"arcade" "arcade" "retro" "arcade" "classic" "arcade"
   "endless" "endless" "surviv" "endless" "dodge" "endless"
   "platform" "platformer" "jump" "platformer" "runner" "endless"
   "shoot" "action" "space" "action" "bullet" "action"
   "puzzle" "puzzle" "logic" "puzzle"
   "snake" "arcade" "snakes" "arcade"})

(def- mechanic-keywords
   {"enemy" "spawning" "enemies" "spawning" "foe" "spawning"
    "collect" "collectibles" "coin" "collectibles" "pickup" "collectibles"
    "score" "score" "points" "score" "timer" "timer"
    "physics" "gravity" "gravity" "gravity" "fall" "gravity"
    "multi" "multiplayer" "versus" "multiplayer" "vs" "multiplayer"
    "snake" "growth" "grid" "grid"})

(defn- extract-kws [prompt-str word-map]
  (def toks (string/split " " (string/ascii-lower prompt-str)))
  # Keep only real matches. `(when m m)` yields nil for unknown tokens, and a bare
  # nil in the body leaks into the result as a JSON null — filter them back out.
  (def kws (seq [t :in toks]
             (def m (get word-map t))
             (when m m)))
  (filter |(not= nil $) kws))

(defn- classify-prompt [prompt-str]
  (def genres (extract-kws prompt-str genre-keywords))
  (def mechs (extract-kws prompt-str mechanic-keywords))
  {:genres (distinct genres)
   :mechanics (distinct mechs)})

# --- template selection ---

(defn- score-template [t genres mechs]
  (var s 0)
  # NOTE: (index-of val coll) — value first, collection second.
  (each g (t :genres)
    (when (index-of g genres) (set s (+ s 3))))
  (each m (t :mechanics)
    (when (index-of m mechs) (set s (+ s 2))))
  (when (and (empty? genres) (empty? mechs))
    # no signal -> prefer the simplest free template
    (when (= 0 (t :price)) (set s (+ s 1))))
  s)

(defn select-template [prompt-str]
  # Use the module-level `templates` def directly — (dyn :templates) is fiber-local
  # and is nil in the accept-loop's handler fibers.
  (def {:genres genres :mechanics mechs} (classify-prompt prompt-str))
  (def scored (seq [t :in templates]
                [t (score-template t genres mechs)]))
  (def best (reduce (fn [[bt bs] [t s]]
                      (if (> s bs) [t s] [bt bs]))
                    [(in templates 0) -1]
                    scored))
  [(in best 0) genres mechs])

# --- parameterization from prompt ---

(defn- pick-color [seed]
  (def palette
    ["#6366f1" "#22d3ee" "#f59e0b" "#ec4899" "#10b981" "#8b5cf6"
     "#ef4444" "#3b82f6" "#f97316" "#14b8a6"])
  (in palette (mod (math/abs (math/floor (* seed 1000))) (length palette))))

(defn- derive-params [prompt-str template]
  (def n (length prompt-str))
  {:title (string (template :name) " — " (string/slice prompt-str 0 (min 24 (length prompt-str))))
   :seed n
   :primary-color (pick-color (/ n 17.0))
   :speed-factor (max 0.6 (min 1.8 (+ 1.0 (/ n 60.0))))
   :enemy-count (max 3 (min 12 (math/floor (/ n 8.0))))
   :prompt prompt-str})

# --- source assembly ---

(defn- read-source [path]
  # Use the PROJECT_ROOT env var (process-global) — dyn is fiber-local and nil
  # in handler fibers.
  (def root (or (os/getenv "PROJECT_ROOT") (os/cwd)))
  (def full (string root "/" path))
  (when (os/stat full :mode)
    (slurp full)))

(defn assemble-game
  "Build a complete game map from a prompt (Layer 1).
   Returns {:id :template :params :source :enhanced}."
  [prompt-str]
  (def [template genres mechs] (select-template prompt-str))
  (def params (derive-params prompt-str template))
  (def base-source (read-source (template :source)))
  (def game
    {:template (template :id)
     :template-name (template :name)
     :params params
     :matched-genres genres
     :matched-mechanics mechs
     :source base-source
     :enhanced false})
  game)

# --- Layer 2: optional LLM enrichment ---

(defn llm-available? []
  (not (nil? (os/getenv "JANETGEN_LLM_API_KEY"))))

# Build the enrichment prompt. Kept self-contained so it works with any
# OpenAI-compatible chat API (set JANETGEN_LLM_BASE_URL to override).
(defn- enrichment-system-prompt []
  "You are a code generator for the Janet programming language using the Raylib
game library via Janet's FFI. Given a base Janet/Raylib game source and a user's
natural-language prompt, produce a MODIFIED, COMPLETE, single-file Janet program
that fulfills the prompt while staying true to the original structure.

Rules:
- Output ONLY valid Janet source code, no markdown fences, no commentary.
- Keep the raylib FFI binding pattern (def rl (ffi/native ...)) intact.
- Target a single playable game loop with :update and :phase logic.
- Keep the build under 30 MB: no embedded assets larger than a few KB; use
  procedural drawing (raylib shapes/text) instead of image files.
- The program must be self-contained and runnable from (main).")

(defn- call-llm [user-prompt]
  (def key (os/getenv "JANETGEN_LLM_API_KEY"))
  (def base-url (or (os/getenv "JANETGEN_LLM_BASE_URL")
                    "https://api.anthropic.com/v1/messages"))
  # Use Janet's net client via a curl subprocess for portability (no extra deps).
  (def payload
    (string "{\"model\":\"claude-haiku-4-5-20251001\",\"max_tokens\":4096,"
            "\"system\":\"" (enrichment-system-prompt) "\","
            "\"messages\":[{\"role\":\"user\",\"content\":\"" user-prompt "\"}]}"))
  # Write payload to a temp file to avoid shell-escaping issues.
  (def pfile (file/temp))
  (file/write pfile payload)
  (file/close pfile)
  (def hdr-key (string "x-api-key: " key))
  (def hdr-content "content-type: application/json")
  (def hdr-anthropic "anthropic-version: 2023-06-01")
  (def cmd (string "curl -s -X POST \"" base-url "\" "
                   "-H \"" hdr-key "\" "
                   "-H \"" hdr-content "\" "
                   "-H \"" hdr-anthropic "\" "
                   "-d @" (pfile)))
  (def res (do (def out (os/shell cmd)) out))
  (os/rm pfile)
  res)

(defn- extract-code-from-llm [resp]
  # Best-effort: if the response is raw code, return it; if it's JSON, pull
  # content[0].text; if it has janet fences, strip them.
  (var t (string/trim resp))
  (when (string/has-prefix? "{" t)
    (def j-peg (peg/compile (quote {:main (* (some (if-not "\"" 1))
                                          "\"text\":\""
                                          (capture (some (if-not "\"" 1)))
                                          "\"")})))
    (def m (peg/match j-peg t))
    (when m (set t (get m 0))))
  # strip markdown fences if present
  (if (string/has-prefix? "```" t)
    (do
      (def lines (string/split "\n" t))
      (def body (slice lines 1 (- (length lines) 1)))
      (string/join body "\n"))
    t))

(defn enhance-game
  "Layer 2: ask the LLM to refine the game source from the prompt.
   Falls back to the base game on any failure."
  [game prompt-str]
  (if (not (llm-available?))
    game
    (try
      (do
        (def llm-input
          (string "Prompt: \"" prompt-str "\"\n\nBase source:\n" (game :source)))
        (def resp (call-llm llm-input))
        (def code (extract-code-from-llm resp))
        (when (and code (> (length (string/trim code)) 50))
          (put game :source code))
        (put game :enhanced true))
      ([e]
        (put game :enhancement-error (string e))
        game))))

# --- top-level generation entry ---

(defn generate-game
  "Generate a game from a natural-language prompt.
   Returns the game map with :source ready to write to disk."
  [prompt-str]
  (def g (assemble-game prompt-str))
  (enhance-game g prompt-str))
