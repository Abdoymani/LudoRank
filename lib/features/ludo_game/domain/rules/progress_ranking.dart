/// The players whose place came from how far their pieces got rather than
/// from reaching the goal: everyone still unranked when the match ended at
/// its length limit, or when the last person withdrew and left several
/// computer players (who are then ranked by progress). Empty otherwise.
///
/// [playerIds] is everyone in the match.
///
/// The one place this rule is written: the result screen and the match log
/// both ask it. ([LudoGameEngine.getResult] does the ranking itself.)
Set<String> rankedByProgress({
  required Iterable<String> playerIds,
  required Set<String> finished,
  required Set<String> withdrawn,
  required bool endedByLimit,
}) {
  final unranked = {
    for (final id in playerIds)
      if (!finished.contains(id) && !withdrawn.contains(id)) id,
  };
  if (endedByLimit || (withdrawn.isNotEmpty && unranked.length > 1)) {
    return unranked;
  }
  return const {};
}
