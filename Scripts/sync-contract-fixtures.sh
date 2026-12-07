#!/bin/bash
#
# Copies the shared mobile-contract fixtures from the Laravel repository into this
# repo so the Swift tests decode the SAME JSON the Laravel tests assert the API
# produces. Run after `WRITE_CONTRACT_FIXTURES=1 php vendor/bin/phpunit --filter
# MobileContractFixturesTest` in the Laravel repo, then commit both.
#
#   Scripts/sync-contract-fixtures.sh [path-to-Laravel-repo] [glob]
#
# The optional glob limits the copy to one module's fixtures, e.g.
#   Scripts/sync-contract-fixtures.sh ~/Development/Kabba 'equipment_audit_*.json'
# (fixtures kept only here — e.g. equipment_audit_v1_*, an older server's
# answers — are never overwritten: the server does not produce them).
#
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LARAVEL="${1:-$ROOT/../Kaaba2}"
SRC="$LARAVEL/tests/Fixtures/mobile-contract"
DST="$ROOT/RentnKingTests/KabbaSyncCore/Fixtures"

[ -d "$SRC" ] || { echo "✖ fixtures not found at $SRC"; exit 1; }
mkdir -p "$DST"
PATTERN="${2:-*.json}"
cp "$SRC"/$PATTERN "$DST"/
echo "▶ synced $(ls "$DST"/*.json | wc -l | tr -d ' ') fixture(s) from $SRC"
ls "$DST"
