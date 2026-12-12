# LudoRank – Tournament & Match Management Business Rules

**Version:** 1.0

## 1. Objective
This document outlines the official business rules for managing tournaments within the LudoRank project. It defines system responsibilities, tournament/match management mechanisms, scoring criteria, and player ranking logic. This document serves as the primary reference for system development.

## 2. System Philosophy
LudoRank is a hybrid system that integrates:
* Ludo Game Engine execution.
* Tournament management.
* Automated scoring.
* Statistics tracking.
* Player ranking.

## 3. System Responsibilities
The system is responsible for:
* Creating and managing tournaments.
* Managing players.
* Managing matches.
* Executing the Ludo game.
* Determining player rankings upon match completion.
* Calculating scores.
* Updating the leaderboard.
* Generating statistics.

## 4. Non-System Responsibilities
The system is **not** responsible for the following, which remain under the control of the Tournament Manager:
* Selecting players for a specific match.
* Distributing players across matches.
* Determining the number of matches within a tournament.
* Enforcing a specific tournament structure.

## 5. Tournament Entity
Each tournament includes:
* **Name**, **Status**, **Game modes**, **Notes**. The number of players (2–4) is chosen per match.
* **Constraints:** Unlimited number of players and matches.

### Tournament Statuses
| Status | Description |
| :--- | :--- |
| Draft | A new tournament |
| Ready | Set up and waiting for its first match (edited like Draft) |
| Running | Currently active tournament |
| Finished | Completed tournament |
| Cancelled | Terminated tournament |

## 6. Player Management
### Adding Players
Players can be added while the tournament is open: Draft, Ready or Running (before or between matches). A Finished or Cancelled tournament takes no new players.
### Rules
* Any number of players may be added.
* **Constraint:** A player cannot be added more than once within the same tournament.

## 7. Match Management
Matches are created manually by the Tournament Manager.
### Validation Rules
Before saving a match, the system verifies:
* The correct number of players is selected.
* All players belong to the tournament (computer players are the exception: they can fill a seat in any match except the final).
* No duplicate players within the same match.

## 8. Scoring System
| Rank | 4-Player Match | 3-Player Match | 2-Player Match |
| :--- | :--- | :--- | :--- |
| 1st | 4 pts | 3 pts | 2 pts |
| 2nd | 3 pts | 2 pts | 1 pt |
| 3rd | 2 pts | 1 pt | - |
| 4th | 1 pt | - | - |

## 9. Leaderboard
* Players are ranked based on their **total points**.
* Ties in total points are broken by: more wins, then the better best placement, then head-to-head among the tied players (who placed above whom in the finished matches they played together). Players level on all of these share the rank. A match with a computer player gives its points but is left out of all three tie-breakers (decision 08, 2026-12-02).
* The final's points are not added: its winner is the champion.

## 10. Statistics
The system maintains metrics for total matches, count of placements (1st-4th), last places, losses, withdrawals, average placement, and last match performance (matches against the computer excluded), plus total points, counted like the standings (matches against the computer included, the final left out).

