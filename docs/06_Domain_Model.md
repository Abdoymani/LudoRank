# نموذج البيانات

## الطبقات

كل feature فيها `domain` و`data` و`presentation`.

- **domain:** Dart صافي: الكيانات، المحرك، الخدمات، وواجهات الـ repositories. ما يستوردش Drift ولا Flutter ولا data. `test/architecture/domain_layer_test.dart` بيمنع ده حتى عن طريق `core`.
- **data:** Drift (DAOs، models، تنفيذ الواجهات في `*_impl.dart`).
- **presentation:** الشاشات والـ providers، بتاخد الواجهات من `injection_container.dart`. الاستثناءات المقصودة في [11](11_Team_Workflow.md).

## الجداول (schema 14)

| الجدول | أهم الأعمدة |
| --- | --- |
| `players` | `id`، `name`، `normalized_name` (للتكرار)، `is_active` (false = مؤرشف)، `nickname`/`avatar`/`notes` (مش مستخدمين في الشاشات) |
| `tournaments` | `id`، `name`، `status`، `game_modes` (مفصولة بفاصلة)، `notes`، `team_mode` و`rules_json` (لسه مش مستخدمين: لبطولات الفرق وقواعد البطولة) |
| `tournament_teams` | الأزواج الثابتة في بطولة الفرق: `tournament_id`، `name` (فاضي لحد بطولات الفرق) |
| `tournament_players` | `tournament_id` + `player_id` (فريد)، `team_id` |
| `matches` | `tournament_id`، `match_number` (1، 2... في البطولة)، `status`، `players_count`، `game_mode`، `limit_rounds`/`limit_minutes`، `starting_seat`، `is_final`، `seat_colors` (ألوان المقاعد، فاضي = العادي)، `game_state_json` (اللقطة وقت اللعب)، `summary_json` (سجل المباراة بعد ما تخلص، ومن 2026-12-09 فيه قواعد المباراة `rules`)، `initial_state_json` + `engine_version` (بداية المباراة المتسجلة، لإعادة المباريات) |
| `match_players` | `match_id`، `player_id`، `seat`، `rank`، `points`، `finished`، `withdrawn`، `team_id` (فريد: مقعد واحد ولاعب واحد لكل مباراة) |
| `match_player_stats` | لكل لاعب في مباراة منتهية: أكل، اتاكل، ستات، رميات، قطع وصلت |
| `match_actions` | كل اللي حصل في المباراة بالترتيب (`seq`): `kind` (`roll`، `move`، `withdraw`، `limit_end`)، `seat`، `dice`، `move`، `automatic`، `play_seconds`. الـ `move` هو `[رقم القطعة، رقم الرمية في الدور، الخطوات]`، من غير خطوات لو القطعة خرجت من البيت (`match_recording.dart`) |

القيم المتخزنة للحالات من `MatchStatus.x.dbValue` و`TournamentStatus.x.dbValue` (`core/database/status_values.dart`). الكمبيوتر صفوف حقيقية في `players` بـ id بيبدأ بـ `bot-`.

## تاريخ الـ schema

| النسخة | التغيير |
| --- | --- |
| 2 | `matches.players_count` |
| 3 | `matches.game_state_json` |
| 4 | مفتاح لـ `tournament_players` وعدم التكرار، و`match_number` حقيقي |
| 5 | البطولات القديمة اللي فيها مباريات بقت `running` |
| 6 | قيود المقاعد واللاعبين (بإعادة بناء الجداول) |
| 7 | أنماط اللعب |
| 8 | شيل `tournaments.rounds` |
| 9 | حد المباراة، سجلها، و`match_player_stats` |
| 10 | `matches.starting_seat` |
| 11 | `matches.is_final` |
| 12 | `tournaments.notes` و`match_players.withdrawn` |
| 13 | `matches.seat_colors` |
| 14 | مكان لإعادة المباريات (`match_actions`، `matches.initial_state_json` و`engine_version`)، ولقواعد البطولة (`tournaments.rules_json`)، وللفرق (`tournament_teams`، `team_id`، `team_mode`) |

كل الترقيات في transaction واحدة وتنفع تتعاد. قواعدها في [11](11_Team_Workflow.md).

## حالة اللعبة المحفوظة

`LudoGameState` بيتحفظ JSON (`ludo_game_state_json_codec.dart`، format 2) بعد كل رمية وحركة: اللاعبين وقطعهم، الدور، اللي خلصوا (`finishedPlayerIds`)، اللي انسحبوا (`withdrawnPlayerIds`)، القواعد، الحد، والسجل. قبل ما يرجع بيتعدل (`ludo_game_state_normalizer.dart`) وبيتأكد منه (`match_game_state_validator.dart`)، ولو فيه تناقض المباراة ما بتفتحش بدل ما تكمل غلط.
