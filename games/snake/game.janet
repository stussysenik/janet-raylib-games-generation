# Snake — classic grid snake. Eat food, grow, don't hit yourself or the walls.
# Prompt-to-game template. Parameterized from the user's prompt at generation time.

(use ../_raylib)

# --- tunable parameters ---
(def TITLE    (or (dyn :game/title) "Snake"))
(def PRIMARY  (or (dyn :game/primary-color) "#10b981"))
(def SPEED    (or (dyn :game/speed-factor) 1.0))

(def COLS 28)
(def ROWS 28)
(def CELL 20)
(def WIN_W (* COLS CELL))
(def WIN_H (* ROWS CELL))
(def TICK_BASE 0.12)                       # seconds per step at SPEED=1
(def TICK_MIN  0.05)

(def SNAKE_COLOR (hex-color PRIMARY))
(def FOOD_COLOR  (hex-color "#ef4444"))

# --- state ---
(def state @{})

(defn place-food []
  (put state :food [(GetRandomValue 0 (dec COLS))
                    (GetRandomValue 0 (dec ROWS))]))

(defn init-state []
  (def mid (math/floor (/ COLS 2)))
  (put state :body (array (tuple mid (math/floor (/ ROWS 2)))
                          (tuple (dec mid) (math/floor (/ ROWS 2)))
                          (tuple (dec (dec mid)) (math/floor (/ ROWS 2)))))
  (put state :dir [1 0])
  (put state :next-dir [1 0])
  (put state :score 0)
  (put state :game-over false)
  (put state :tick-accum 0)
  (put state :tick-rate TICK_BASE)
  (place-food))

(defn step []
  (def body (state :body))
  (put state :dir (state :next-dir))
  (def dir (state :dir))
  (def head (array/peek body))
  (def new-head [(+ (head 0) (dir 0)) (+ (head 1) (dir 1))])

  # wall collision
  (def wall-hit (or (< (new-head 0) 0) (>= (new-head 0) COLS)
                    (< (new-head 1) 0) (>= (new-head 1) ROWS)))

  # self collision
  (def self-hit
    (when (not wall-hit)
      (var hit false)
      (each segment body
        (when (and (= (segment 0) (new-head 0))
                   (= (segment 1) (new-head 1)))
          (set hit true)))
      hit))

  (if (or wall-hit self-hit)
    (put state :game-over true)
    (do
      # pop tail unless we just ate (check before pushing so length is right)
      (def ate (and (= (new-head 0) ((state :food) 0))
                    (= (new-head 1) ((state :food) 1))))
      (array/push body new-head)
      (if ate
        (do (put state :score (inc (state :score)))
            (put state :tick-rate (max TICK_MIN (* (state :tick-rate) 0.97)))
            (place-food))
        (array/remove body 0)))))

(defn update [dt]
  (if (state :game-over)
    (when (IsKeyPressed KEY_R) (init-state))
    (do
      # queue next direction (no 180-degree reversals)
      (def dir (state :dir))
      (cond
        (and (IsKeyPressed KEY_UP) (not= (dir 1) 1))    (put state :next-dir [0 -1])
        (and (IsKeyPressed KEY_DOWN) (not= (dir 1) -1)) (put state :next-dir [0 1])
        (and (IsKeyPressed KEY_LEFT) (not= (dir 0) 1))  (put state :next-dir [-1 0])
        (and (IsKeyPressed KEY_RIGHT) (not= (dir 0) -1)) (put state :next-dir [1 0]))

      (put state :tick-accum (+ (state :tick-accum) dt))
      (when (>= (state :tick-accum) (state :tick-rate))
        (put state :tick-accum 0)
        (step)))))

(defn grid->px [cx cy]
  (tuple (* cx CELL) (* cy CELL)))

(defn draw []
  (ClearBackground DARKGRAY)
  (def body (state :body))
  (def food (state :food))

  # border
  (DrawRectangleLines 0 0 WIN_W WIN_H LIGHTGRAY)

  # food
  (def food-px (grid->px (food 0) (food 1)))
  (DrawRectangle (+ (food-px 0) 2) (+ (food-px 1) 2) (- CELL 4) (- CELL 4) FOOD_COLOR)

  # snake
  (eachp [i segment] body
    (def p (grid->px (segment 0) (segment 1)))
    (DrawRectangle (+ (p 0) 1) (+ (p 1) 1) (- CELL 2) (- CELL 2)
                   (if (= i (dec (length body))) WHITE SNAKE_COLOR)))

  # score
  (DrawText (string "Score: " (state :score)) 8 6 20 WHITE)

  (when (state :game-over)
    (DrawText "GAME OVER" (- (/ WIN_W 2) 90) (- (/ WIN_H 2) 20) 40 WHITE)
    (DrawText "Press R to restart" (- (/ WIN_W 2) 110) (+ (/ WIN_H 2) 30) 20 LIGHTGRAY)))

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
