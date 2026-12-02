# Separate critical traffic follow-up

Status: known junction-admission inconsistency; deliberately NOT changed by the
festival campaign implementation. Vehicle cap 20 is a provisional mitigation.

Previously reproduced during Phase 4.1 at IntersectionController16: west candidate
wins priority while blocked by an unreserved east candidate's physical body; east
has a clear exit/occupancy excluding itself but loses priority. Holder remains zero,
and both wait through repeated cycles. The code mismatch remains between
`junction_coordinator.gd::_winner()` and `speed_limit()` occupancy eligibility.
This campaign work did not repeat that prolonged investigation on the latest map.

A separate corrective task should align candidate eligibility with admission checks
while retaining exclusive reservations and protection of every physically occupied
conflict area. It must NOT release valid occupied grants, delete waiting queues,
reroute traffic, add lane changing or modify campaign objectives to hide the problem.

Acceptance: regression fixture for the conflicting eligibility case; red/yellow,
occupied-core/player-blocking and fairness suites still pass; normal-rate queues
resume after obstruction clears; extended current-map run respects cap 20. Review
the known North2/South5 physical conflict independently if it reappears. No traffic
stability improvement is claimed by adding campaign scenes.
