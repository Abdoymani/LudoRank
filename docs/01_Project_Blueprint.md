# Business Rules
## LudoRank
Version: 1.0
Status: Draft

---

# 1. Introduction

This document defines the official Business Rules of the LudoRank platform.

These rules are the single source of truth for the application.

Any implementation in the database, domain layer, UI, or game engine must follow these rules.

---

# 2. Project Scope

LudoRank consists of two connected systems.

1. Tournament Management System
2. Interactive Ludo Game Engine

The Tournament System is responsible for managing tournaments.

The Game Engine is responsible for playing the actual Ludo match.

After each match finishes, the Game Engine automatically sends the final result to the Tournament Engine.

---

# 3. General Principles

The application is:

- Offline First
- Local Database
- No Internet Required
- Fast
- Simple
- Fair
- Automatic Score Calculation

---

# 4. Player Rules

A player can:

- Be created.
- Be edited.
- Be archived (hidden from lists and pickers; kept in standings, history and stats). See docs/04.
- Participate in multiple tournaments.
- Participate in multiple matches.

A player cannot:

- Participate twice in the same match.
- Participate twice in the same tournament.

Each player has a permanent unique identifier.

---

# 5. Tournament Rules

Each tournament has:

- Unique ID
- Name
- Creation Date
- Status
- Rules
- Players
- Matches

Tournament Status:

- Draft
- Ready
- Running
- Finished
- Cancelled

(There is no "Archived" tournament status; see docs/04.)

The name and notes can be changed in any status (see 04_Tournament_Workflow.md).

Game modes can be changed while the tournament is open (Draft, Ready, Running) and has no match yet (cancelled matches do not count).

Players can be added to Draft, Ready and Running tournaments (decision 2026-11-22, see 08_Decisions.md), never to Finished or Cancelled ones.

Finished and Cancelled tournaments are otherwise read-only, except that one with no match (cancelled matches do not count) can still be deleted.

---

# 6. Tournament Player Rules

A player joins a tournament only once.

Player statistics inside a tournament are not stored: they are computed from the tournament's finished matches, and they are independent from global statistics.

---

# 7. Match Rules

A match belongs to exactly one tournament.

A match has:

- ID
- Tournament
- Match number
- Game mode
- Players
- Status
- Winner
- Start Time
- Finish Time

Match Status:

- Pending (created, not started)
- Playing
- Finished
- Cancelled

---

# 8. Match Player Rules

Each MatchPlayer belongs to:

- One Match
- One Player

Each MatchPlayer stores:

- Final Position
- Points Earned
- Score
- Is Winner
- Is Withdrawn

---

# 9. Supported Match Types

The application supports:

- 2 Players
- 3 Players
- 4 Players

The number of players is chosen for each match (2–4), not for the tournament (decision 08).

---

# 10. Point System

## Two Players

1st Place = 2 Points

2nd Place = 1 Point

---

## Three Players

1st Place = 3 Points

2nd Place = 2 Points

3rd Place = 1 Point

---

## Four Players

1st Place = 4 Points

2nd Place = 3 Points

3rd Place = 2 Points

4th Place = 1 Point

Points are calculated automatically after each match.

---

# 11. Winner Rules

Each match has exactly one winner.

The winner is determined by the Game Engine.

Manual winner selection is not allowed.

---

# 12. Ranking Rules

Tournament ranking is based on Total Points.

The player with the highest total points ranks first.

Ranking updates automatically after every finished match.

---

# 13. Tie Rules

If two or more players have the same number of points, they are separated by (decided 2026-11-29, see 08_Decisions.md):

1. Total Wins (first places)
2. Best Placement (2nd beats 3rd...)
3. Head-to-Head Result (who placed above whom in the finished matches they played together)
4. Shared Position (level on all of the above)

A match with a computer player gives its points but is left out of all three tie-breakers (decision 08, 2026-12-02).

The final's points are not added to the standings: its winner is the champion.

---

# 14. Withdrawal Rules

A player may withdraw from a match while it is played (decision 08, 2026-12-02).

If a player withdraws during a match:

- The player receives the last available position (the first to withdraw is last).
- The player receives the normal points of that position.
- The player is marked as Withdrawn; their tokens leave the board and their turns are skipped.
- If only computer players are left, the match ends at once and they are ranked by progress.

A withdrawal affects that match only: the player stays in the tournament. Previous finished matches remain unchanged. Withdrawing from a whole tournament is not implemented.

---

# 15. Match Cancellation Rules

Cancelled matches:

- Give no points.
- Do not affect rankings.
- Remain stored in history.

---

# 16. Automatic Calculations

After every finished match the system automatically updates:

- Match Result
- Player Points
- Tournament Ranking
- Statistics
- Wins
- Losses

No manual calculations are allowed.

---

# 17. Statistics

The system calculates:

- Matches Played
- Wins
- Losses
- Total Points (counted like the standings: matches with a computer player included, the final left out, cancelled tournaments included; decision 08, 2026-12-06)
- Average Placement (points differ with the number of players)
- Win Rate
- First Places
- Last Places
- Longest Win Streak
- Total Withdrawals

Statistics are updated automatically.

---

# 18. Game Engine Responsibility

The Game Engine is responsible for:

- Dice
- Turn Order
- Piece Movement
- Kill Rules
- Safe Zones
- Home Rules
- Winning Detection

The Tournament Engine must never calculate gameplay.

---

# 19. Tournament Engine Responsibility

The Tournament Engine is responsible for:

- Tournament Creation
- Player Assignment
- Match Setup (the organiser picks the players; the least-played are suggested first; no automatic schedule)
- Ranking
- Statistics
- Leaderboard

It does not control gameplay.

---

# 20. Manual Editing Rules

Administrators (or tournament owner) may edit:

- Tournament Name
- Notes

Administrators cannot manually edit:

- Winner
- Points
- Rankings

unless using future Admin Override functionality.

---

# 21. Data Integrity Rules

Every entity has a unique ID.

Deleting a tournament does not delete players.

Deleting a player is not allowed if they are in any match that was not cancelled (pending, playing or finished), or if they are in a Finished tournament (decision 08, 2026-12-05). The app suggests archiving them instead: an archived player is hidden from the players list but stays in every result.

Historical data must never be lost.

---

# 22. Future Features

Reserved for:

- Online Sync
- Cloud Backup
- Multiplayer
- Friends
- Achievements
- Seasons
- ELO Ranking
- AI Match Analysis

---

End of Document