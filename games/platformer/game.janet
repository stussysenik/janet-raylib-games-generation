# Platformer — run and jump across floating platforms, collect coins.
# Prompt-to-game template. Parameterized from the user's prompt at generation time.

(use ../_raylib)

# --- tunable parameters ---
(def TITLE    (or (dyn :game/title) "Platformer"))
(def PRIMARY  (or (dyn :game/primary-color) "#8b5cf6"))
(def SPEED    (or (dyn :game/speed-factor) 1.0))

(def WIN_W 900)
(def WIN_H 560)
(def GRAVITY 1500)
(def JUMP_V 560)                           # jump velocity magnitude (applied as -JUMP_V)
(def MOVE_SPEED (* 260 SPEED))
(def PLAYER_W 30)
(def PLAYER_H 40)

(def PLAYER_COLOR (hex-color PRIMARY))
(def COIN_COLOR   (hex-color "#f59e0b"))

# --- static level (grid of platforms + coin positions) ---
(def PLATFORMS
  @[(rect 0 520 240 40)
    (rect 300 440 160 24)
    (rect 520 380 120 24)
    (rect 700 320 180 24)
    (rect 460 260 120 24)
    (rect 200 220 150 24)
    (rect 0 160 120 24)
    (rect 620 520 260 40)])

(def COIN_SPAWNS
  @[[360 410] [570 350] [760 290] [510 230] [250 190] [60 130] [720 490]])

# --- state ---
(def state @{})

(defn init-state []
  (put state :px 60)
 (put state :py 400)
 (put state :vx 0)
 (put state :vy 0)
 (put state :on-ground false)
 (put state :coins (array ;COIN_SPAWNS))
 (put state :score 0)
 (put state :game-over false))

(defn update [dt]
  (if (state :game-over)
    (when (IsKeyPressed KEY_R) (init-state))
    (do
      # horizontal input
      (var vx 0)
      (when (IsKeyDown KEY_LEFT)  (set vx (- MOVE_SPEED)))
      (when (IsKeyDown KEY_RIGHT) (set vx MOVE_SPEED))
      (put state :vx vx)

      # jump
      (when (and (state :on-ground) (IsKeyPressed KEY_SPACE))
        (put state :vy (- JUMP_V))
        (put state :on-ground false))

      # gravity
      (put state :vy (+ (state :vy) (* GRAVITY dt)))

      # integrate + collide (axis-separated)
      (def px (state :px))
      (def py (state :py))
      (var nx (+ px (* vx dt)))
      (var ny (+ py (* (state :vy) dt)))

      # clamp to screen horizontally
      (set nx (clamp nx 0 (- WIN_W PLAYER_W)))

      # platform collisions
      (var on-ground false)
      (each p PLATFORMS
        (def px0 (p 0))
        (def py0 (p 1))
        (def pw (p 2))
        (def ph (p 3))
        # horizontal resolve
        (when (CheckCollisionRecs (rect nx py PLAYER_W PLAYER_H)
                                  (rect px0 py0 pw ph))
          (if (> vx 0) (set nx (- px0 PLAYER_W)) (set nx (+ px0 pw)))
          (set vx 0))
        # vertical resolve
        (when (CheckCollisionRecs (rect nx ny PLAYER_W PLAYER_H)
                                  (rect px0 py0 pw ph))
          (if (> (state :vy) 0)
            (do (set ny (- py0 PLAYER_H))
                (put state :vy 0)
                (set on-ground true))
            (do (set ny (+ py0 ph))
                (put state :vy 0)))))

      (put state :px nx)
      (put state :py ny)
      (put state :vx vx)
      (put state :on-ground on-ground)

      # fell off the world
      (when (> py WIN_H)
        (put state :game-over true))

      # coin collection
      (def remaining
        (filter |(not (CheckCollisionRecs (rect nx ny PLAYER_W PLAYER_H)
                                         (rect ($ 0) ($ 1) 18 18)))
                (state :coins)))
      (put state :score (+ (state :score) (- (length (state :coins)) (length remaining))))
      (put state :coins remaining))))

(defn draw []
  (ClearBackground (hex-color "#1e293b"))

  # platforms
  (each p PLATFORMS
    (DrawRectangle (p 0) (p 1) (p 2) (p 3) (hex-color "#334155"))
    (DrawRectangle (p 0) (p 1) (p 2) 4 LIGHTGRAY))

  # coins
  (each c (state :coins)
    (DrawCircle (+ (c 0) 9) (+ (c 1) 9) 8 COIN_COLOR))

  # player (positions are floats from physics -> floor to ints for drawing)
  (DrawRectangle (math/floor (state :px)) (math/floor (state :py)) PLAYER_W PLAYER_H PLAYER_COLOR)

  # HUD
  (DrawText (string "Coins: " (state :score) "/" (length COIN_SPAWNS)) 12 10 22 WHITE)
  (DrawText "ARROWS move  SPACE jump" 12 40 16 LIGHTGRAY)

  (when (state :game-over)
    (DrawText "YOU FELL" (math/floor (- (/ WIN_W 2) 80)) (math/floor (- (/ WIN_H 2) 20)) 44 WHITE)
    (DrawText "Press R to restart" (math/floor (- (/ WIN_W 2) 120)) (math/floor (+ (/ WIN_H 2) 30)) 20 LIGHTGRAY)))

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
