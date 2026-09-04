# In-memory catalog of game templates + generated games.
# Data-oriented: pure data tables, no hidden state.

# --- the template catalog ---

(def templates
  [{:id "pong"
    :name "Pong"
    :tagline "The classic two-paddle duel."
    :category "arcade"
    :price 0
    :genres ["arcade" "retro" "multiplayer"]
    :mechanics ["bouncing" "paddles" "score"]
    :thumbnail "/assets/pong.svg"
    :source "games/pong/game.janet"
    :description "Two paddles, one ball, zero excuses. Your first prompt-to-game starting point."}
   {:id "snake"
    :name "Snake"
    :tagline "Eat. Grow. Don't bite yourself."
    :category "arcade"
    :price 0
    :genres ["arcade" "retro" "single-player"]
    :mechanics ["grid" "growth" "collision"]
    :thumbnail "/assets/snake.svg"
    :source "games/snake/game.janet"
    :description "The timeless grid chase. A perfect template for learning game loops and input."}
   {:id "dodger"
    :name "Dodger"
    :tagline "Survive the falling sky."
    :category "arcade"
    :price 4
    :genres ["arcade" "endless" "reflex"]
    :mechanics ["dodging" "spawning" "difficulty-ramp"]
    :thumbnail "/assets/dodger.svg"
    :source "games/dodger/game.janet"
    :description "Endless dodge-'em-up. Great for teaching spawn waves and accelerating difficulty."}
   {:id "platformer"
    :name "Tiny Platformer"
    :tagline "Jump. Land. Repeat."
    :category "platformer"
    :price 9
    :genres ["platformer" "single-player" "physics"]
    :mechanics ["gravity" "jumping" "tiles" "collectibles"]
    :thumbnail "/assets/platformer.svg"
    :source "games/platformer/game.janet"
    :description "A small tile-based platformer with gravity, jumps, and coins to collect."}])

# quick index by id
(defn- build-index [coll]
  (def t @{})
  (each e coll (put t (e :id) e))
  t)

(def- template-index (build-index templates))

(defn get-template [id] (in template-index id))
(defn list-templates [&opt query]
  (default query "")
  (def q (string/ascii-lower (string/trim query)))
  (if (empty? q)
    templates
    (filter (fn [t]
              (or (string/find q (string/ascii-lower (t :name)))
                  (string/find q (string/ascii-lower (t :category)))
                  (string/find q (string/ascii-lower (t :tagline)))
                  (some |(string/find q (string/ascii-lower $)) (t :genres))))
            templates)))

# --- generated games (session store) ---

# { id -> {:id :prompt :template :source :status :created-at :build :size} }
(def generated @{})

# monotonic-ish id counter
(var gen-counter 0)
(defn- next-id []
  (set gen-counter (inc gen-counter))
  (string "gen_" gen-counter))

(defn add-generated [entry]
  (def id (next-id))
  (def rec @{})
  (put rec :id id)
  (put rec :prompt (entry :prompt))
  (put rec :template (entry :template))
  (put rec :template-name (entry :template-name))
  (put rec :params (entry :params))
  (put rec :enhanced (entry :enhanced))
  (put rec :status "x")
  (put rec :created-at (os/time))
  (put generated id rec)
  rec)

(defn update-generated [id f]
  (when-let [rec (get generated id)]
    (put generated id (f rec))
    (get generated id)))

(defn get-generated [id] (get generated id))
(defn list-generated []
  (sort-by |($ :created-at) (values generated)))
