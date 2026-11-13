#!/usr/bin/env bash
# Mostra a trilha de auditoria legível, ao vivo, num segundo terminal (tmux/painel).
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$ROOT/audit" && touch "$ROOT/audit/audit.jsonl"
tail -n 50 -f "$ROOT/audit/audit.jsonl" | jq -r '
  "\(.ts | sub("T";" ") | .[0:19])  \(.tool | . + (" " * (18 - length)))  \(.policy.decision | ascii_upcase)" +
  (if .approval then "  aprovação=\(.approval.ticket? // .approval)" else "" end) +
  "  em nome de \(.on_behalf_of)" +
  (if .policy.reason then "\n    ↳ \(.policy.reason)" else "" end)'
