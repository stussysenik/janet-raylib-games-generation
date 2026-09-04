# Dodger — endless dodge. Move to avoid falling enemies, survive, score rises.
# Prompt-to-game template. Parameterized from the user's prompt at generation time.

(use ../_raylib)

# --- tunable parameters ---
(def TITLE    (or (dyn :game/title) "Dodger"))
(def PRIMARY  (or (dyn :game/primary-color) "#22d3ee"))
(def SPEED    (or (dyn :game/speed-factor) 1.0))
(def ENEMY_N  (or (dyn :game/enemy-count) 6))

(def WIN_W 600)
(def WIN_H 700)
(def PLAYER_W 46)
(def PLAYER_H 46)
(def ENEMY_W 34)
(def ENEMY_H 34)
(def PLAYER_SPEED (* 320 SPEED))
(def SPAWN_GAP 0.55)                       # seconds between spawns at SPEED=1

(def PLAYER_COLOR (hex-color PRIMARY))
(def ENEMY_COLOR  (hex-color "#f59e0b"))

# --- state ---
(def state @{})

(defn spawn-enemy []
  (def x (GetRandomValue 10 (- WIN_W ENEMY_W 10)))
  (array/push (state :enemies) @{:x x :y (- 0) :vy (+ 120 (* (GetRandomValue 0 120) SPEED))}))

(defn init-state []
  (put state :player [(- (/ WIN_W 2) (/ PLAYER_W 2)) (- WIN_H 80)])
  (put state :enemies @[])
  (put state :spawn-accum 0)
  (put state :spawn-rate SPAWN_GAP)
  (put state :score 0)
  (put state :time 0)
  (put state :game-over false))

(defn update [dt]
  (if (state :game-over)
    (when (IsKeyPressed KEY_R) (init-state))
    (do
      # movement
      (def player (state :player))
      (var px (player 0))
      (var py (player 1))
      (when (IsKeyDown KEY_LEFT)  (set px (- px (* PLAYER_SPEED dt))))
      (when (IsKeyDown KEY_RIGHT) (set px (+ px (* PLAYER_SPEED dt))))
      (put state :player [(clamp px 0 (- WIN_W PLAYER_W)) py])

      # spawn
      (put state :spawn-accum (+ (state :spawn-accum) dt))
      (when (>= (state :spawn-accum) (state :spawn-rate))
        (put state :spawn-accum 0)
        (spawn-enemy)
        (put state :spawn-rate (max 0.18 (* SPAWN_GAP 0.6 (/ (+ (state :time) 1))))))

      # update enemies + collision
      (def player (state :player))
      (var px (player 0))
      (var py (player 1))
      (var alive true)
      (each e (state :enemies)
        (put e :y (+ (e :y) (* (e :vy) dt)))
        (when (CheckCollisionRecs (rect px py PLAYER_W PLAYER_H)
                                  (rect (e :x) (e :y) ENEMY_W ENEMY_H))
          (set alive false)))
      (when (not alive) (put state :game-over true))

      # cull off-screen, award score
      (var survived 0)
      (each e (state :enemies)
        (when (< (e :y) WIN_H)
          (set survived (inc survived))))
      (put state :enemies (filter |(< ($ :y) WIN_H) (state :enemies)))
      (put state :score (+ (state :score) survived))
      (put state :time (+ (state :time) dt)))))

(defn draw []
  (ClearBackground DARKGRAY)
  (def player (state :player))

  # enemies
  (each e (state :enemies)
    (DrawRectangle (math/floor (e :x)) (math/floor (e :y)) ENEMY_W ENEMY_H ENEMY_COLOR))

  # player
  (DrawRectangle (math/floor (player 0)) (math/floor (player 1)) PLAYER_W PLAYER_H PLAYER_COLOR)

  # score + time
  (DrawText (string "Score: " (state :score)) 10 10 24 WHITE)
  (DrawText (string (math/floor (state :time)) "s") (- WIN_W 60) 10 24 LIGHTGRAY)

  (when (state :game-over)
    (DrawText "GAME OVER" (- (/ WIN_W 2) 100) (- (/ WIN_H 2) 20) 44 WHITE)
    (DrawText (string "Score: " (state :score)) (- (/ WIN_W 2) 70) (+ (/ WIN_H 2) 30) 28 LIGHTGRAY)
    (DrawText "Press R to restart" (- (/ WIN_W 2) 120) (+ (/ WIN_H 2) 70) 20 LIGHTGRAY)))

# --- main loop ---
(defn main [& args]
  (InitWindow WIN_W WIN_H TITLE)
  (SetTargetFPS 60)
  (init-state)
  (while (not (WindowShouldClose))
    (update (GetFrameTime))
    (BeginDrawing)
    (draw)
    (EndDrawing))
  (CloseWindow))

(main)
