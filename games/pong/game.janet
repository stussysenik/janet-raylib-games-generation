# Pong — classic two-paddle ball game.
# Prompt-to-game template. Parameterized from the user's prompt at generation time.

(use ../_raylib)

# --- tunable parameters (filled by the generator) ---
(def TITLE       (or (dyn :game/title) "Pong"))
(def PRIMARY     (or (dyn :game/primary-color) "#6366f1"))
(def SPEED       (or (dyn :game/speed-factor) 1.0))
(def WIN_W 800)
(def WIN_H 500)

(def PADDLE_W 12)
(def PADDLE_H 90)
(def BALL_R 8)
(def PAD_SPEED 360)
(def BALL_SPEED (* 300 SPEED))

(def P1_COLOR (hex-color PRIMARY))
(def P2_COLOR (hex-color "#ef4444"))
(def BALL_COLOR WHITE)

# --- state (initialized in init-state, not at top level, so the file parses
#     headless without libraylib present) ---
(def state @{})

(defn reset-ball [dir]
  (put state :ball [(/ WIN_W 2) (/ WIN_H 2)])
  (put state :vball [(* BALL_SPEED dir)
                     (* (GetRandomValue -100 100) SPEED)]))

(defn init-state []
  (put state :p1y (- (/ WIN_H 2) (/ PADDLE_H 2)))
  (put state :p2y (- (/ WIN_H 2) (/ PADDLE_H 2)))
  (put state :score1 0)
  (put state :score2 0)
  (reset-ball 1))

(defn clamp [v lo hi] (max lo (min hi v)))

(defn update [dt]
  (def ball (state :ball))
  (def vball (state :vball))

  # player 1 (left) — W/S
  (when (IsKeyDown KEY_W)
    (put state :p1y (- (state :p1y) (* PAD_SPEED dt))))
  (when (IsKeyDown KEY_S)
    (put state :p1y (+ (state :p1y) (* PAD_SPEED dt))))
  (put state :p1y (clamp (state :p1y) 0 (- WIN_H PADDLE_H)))

  # player 2 (right) — UP/DOWN
  (when (IsKeyDown KEY_UP)
    (put state :p2y (- (state :p2y) (* PAD_SPEED dt))))
  (when (IsKeyDown KEY_DOWN)
    (put state :p2y (+ (state :p2y) (* PAD_SPEED dt))))
  (put state :p2y (clamp (state :p2y) 0 (- WIN_H PADDLE_H)))

  # move ball
  (put state :ball [(+ (ball 0) (* (vball 0) dt))
                    (+ (ball 1) (* (vball 1) dt))])

  # top/bottom bounce
  (when (or (<= (ball 1) BALL_R) (>= (ball 1) (- WIN_H BALL_R)))
    (put state :vball [(vball 0) (* -1 (vball 1))]))

  # paddle collisions
  (def bx (ball 0))
  (def by (ball 1))
  (when (and (<= bx (+ PADDLE_W BALL_R))
             (>= bx PADDLE_W)
             (>= by (state :p1y))
             (<= by (+ (state :p1y) PADDLE_H)))
    (put state :vball [(math/abs (vball 0)) (vball 1)]))
  (when (and (>= bx (- WIN_W PADDLE_W BALL_R))
             (<= bx (- WIN_W PADDLE_W))
             (>= by (state :p2y))
             (<= by (+ (state :p2y) PADDLE_H)))
    (put state :vball [(* -1 (math/abs (vball 0))) (vball 1)]))

  # scoring
  (when (< bx 0)
    (put state :score2 (inc (state :score2)))
    (reset-ball 1))
  (when (> bx WIN_W)
    (put state :score1 (inc (state :score1)))
    (reset-ball -1)))

(defn draw []
  (ClearBackground DARKGRAY)
  (def ball (state :ball))

  # center dashed line
  (var y 10)
  (while (< y (- WIN_H 10))
    (DrawRectangle (math/floor (- (/ WIN_W 2) 2)) y 4 16 LIGHTGRAY)
    (set y (+ y 30)))

  # paddles (positions are floats from physics -> floor to ints for drawing)
  (DrawRectangle 20 (math/floor (state :p1y)) PADDLE_W PADDLE_H P1_COLOR)
  (DrawRectangle (math/floor (- WIN_W 20 PADDLE_W)) (math/floor (state :p2y)) PADDLE_W PADDLE_H P2_COLOR)

  # ball
  (DrawCircle (math/floor (ball 0)) (math/floor (ball 1)) BALL_R BALL_COLOR)

  # score
  (DrawText (string (state :score1)) (math/floor (- (/ WIN_W 4) 24)) 20 48 WHITE)
  (DrawText (string (state :score2)) (math/floor (- (* 3 (/ WIN_W 4)) 24)) 20 48 WHITE)

  (DrawText "W/S" 24 (math/floor (- WIN_H 36)) 16 LIGHTGRAY)
  (DrawText "UP/DOWN" (math/floor (- WIN_W 110)) (math/floor (- WIN_H 36)) 16 LIGHTGRAY))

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
