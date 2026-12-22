--- Rail pieces of the load test builder: directions, curves, branch and merge (Factorio 2.x,
--- determined by a search in the game). Given relative to a straight rail.
local Track = {}

-- directions: f = direction of travel, r = right of it, dir = direction (16 steps), rail = direction of straight rails
Track.O = {
  N = { f = { 0, -1 }, r = { 1, 0 }, dir = 0, rail = 0, left = "W", back = "S" },
  E = { f = { 1, 0 }, r = { 0, 1 }, dir = 4, rail = 4, left = "N", back = "W" },
  S = { f = { 0, 1 }, r = { -1, 0 }, dir = 8, rail = 0, left = "E", back = "N" },
  W = { f = { -1, 0 }, r = { 0, -1 }, dir = 12, rail = 4, left = "S", back = "E" },
}

-- { name, direction, dx, dy } – the first 4 pieces; *_END = position of the following straight piece
-- 90° right curve (only N→E for the entrance and E→S for the exit of the yard)
Track.RIGHT = {
  N = { { "curved-rail-a", 2, 0, -3 }, { "curved-rail-b", 2, 2, -8 }, { "curved-rail-b", 12, 6, -12 }, { "curved-rail-a", 12, 11, -14 } },
  E = { { "curved-rail-a", 6, 3, 0 }, { "curved-rail-b", 6, 8, 2 }, { "curved-rail-b", 0, 12, 6 }, { "curved-rail-a", 0, 14, 11 } },
}
-- diagonal ladder of switches: horizontal (east) → diagonal (south-east) and branch diagonal → east.
Track.E_TO_SE = { { "curved-rail-a", 6, 3, 0 }, { "curved-rail-b", 6, 8, 2 } }       -- then the diagonal at (11, 5)
Track.SE_TO_E = { { "curved-rail-b", 14, 3, 3 }, { "curved-rail-a", 14, 8, 5 } }     -- then the straight at (11, 5)
Track.DIAGONAL_SE = 6 -- direction of diagonal straight rails (step 2, 2)

Track.DIVERGE = {
  N = { { "curved-rail-a", 2, 0, -3 }, { "half-diagonal-rail", 2, 2, -8 }, { "half-diagonal-rail", 2, 4, -12 }, { "curved-rail-a", 10, 6, -17 } },
  E = { { "curved-rail-a", 6, 3, 0 }, { "half-diagonal-rail", 6, 8, 2 }, { "half-diagonal-rail", 6, 12, 4 }, { "curved-rail-a", 14, 17, 6 } },
  S = { { "curved-rail-a", 10, 0, 3 }, { "half-diagonal-rail", 2, -2, 8 }, { "half-diagonal-rail", 2, -4, 12 }, { "curved-rail-a", 2, -6, 17 } },
  W = { { "curved-rail-a", 14, -3, 0 }, { "half-diagonal-rail", 6, -8, -2 }, { "half-diagonal-rail", 6, -12, -4 }, { "curved-rail-a", 6, -17, -6 } },
}
Track.MERGE = {
  N = { { "curved-rail-a", 8, 0, 3 }, { "half-diagonal-rail", 0, 2, 8 }, { "half-diagonal-rail", 0, 4, 12 }, { "curved-rail-a", 0, 6, 17 } },
  E = { { "curved-rail-a", 12, -3, 0 }, { "half-diagonal-rail", 4, -8, 2 }, { "half-diagonal-rail", 4, -12, 4 }, { "curved-rail-a", 4, -17, 6 } },
  S = { { "curved-rail-a", 0, 0, -3 }, { "half-diagonal-rail", 0, -2, -8 }, { "half-diagonal-rail", 0, -4, -12 }, { "curved-rail-a", 8, -6, -17 } },
  W = { { "curved-rail-a", 4, 3, 0 }, { "half-diagonal-rail", 4, 8, -2 }, { "half-diagonal-rail", 4, 12, -4 }, { "curved-rail-a", 12, 17, -6 } },
}

return Track
