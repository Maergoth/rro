# World upgrades and recovery

[Alpha 3](ALPHA_3_CHANGES.md) uses the existing `rro.v1` protocol and save family. Its game version is `0.3.0-alpha.3`. The database revision is a separate counter. The two Windows packages from the [December 20 playtest](design/PLAYTEST-DEC20.md) predate these checks.

## Before starting a new server version

1. Announce the maintenance window, stop new sessions and shut the server down normally. Confirm the server process has exited. Keep the matching previous server package and content.
2. Copy the **whole data directory** to private backup storage. The standalone default is `data/rro-v1.sqlite`. An embedded local career uses `data/career.sqlite`. Check the actual configured path. Keep any WAL and shared-memory files with that same snapshot. Never overlay one copy’s sidecar files on another database.
3. Keep an untouched copy. Rehearse in a separate directory with the same content as the proposed server and no public routing. Check the account roster, one known employee’s skill total, wallet, last completed receipt and parked vehicle. Shut down the rehearsal server and inspect its upgraded copy as below.
4. Proceed only when the report is clean and the known records match. On failure keep admissions closed, preserve both copies and the logs, and restore the previous package, content and **matching directory** together. Verify again with the old executable. Never set the revision by hand or point an old binary at an upgraded file. Record which writes, if any, occurred since the backup before reopening.

The [preflight check](../apps/server/src/migrations.ts) accepts an empty database, a legacy family 1 save at revision 0, or a verified prefix of the installed revisions. It rejects a newer family, unknown revisions, gaps, mismatched migration names and missing required objects before the legacy bootstrap writes. New worlds and old saves pass through the same baseline. The [database](../apps/server/src/database.ts) applies pending numbered revisions, records them in `world_migrations` and verifies foreign keys in one write transaction. An exception rolls back that revision batch. The older roster, skill and base-schema upgrades have separate transaction boundaries. Always take the full backup.

| Revision | Adds | Limits for older saves |
|---|---|---|
| 1 | [Append-only history](../apps/server/src/world-journal.ts) for wallets, restaurant treasuries, ledger entries and shift state | Opening balances and surviving shifts start at a baseline. Historical ledger entries retain their timestamps. Earlier state transitions cannot be reconstructed. |
| 2 | [Account exports](CAREER.md#export-your-account-data) with session-bound paging and public moderation events | Active bans carry forward. Earlier cleared bans and kicks cannot be recovered. |

## Inspect a private copy

Run from the source root with the matching content and Node toolchain. Replace the path with the **copy** of the upgraded world.

```powershell
npm.cmd run build:server
node tools/world-audit.mjs "D:\Rehearsal\data\rro-v1.sqlite"
```

The [operator tool](../tools/world-audit.mjs) opens an existing file read-only. Exit 0 means the checks passed, 1 means there are issues, and 2 means verification could not run. A pre-upgrade database must be rehearsed in isolation before the tool can read it. The server also checks persistent worlds 15 seconds after startup and 15 minutes after each completed scan. A separate worker has a 15-second timeout and a 48 MiB old-generation JavaScript heap limit. A timeout or worker error needs investigation. Look for `server.world-audit` or the verification error in `logs/server.log`.

| Issue | What to compare before making any correction |
|---|---|
| storage, references | SQLite quick check and foreign keys against a known good copy |
| wallet, balance | Shared wallet and character balances, and the most recent wallet and treasury facts |
| journal | Each retained ledger entry’s amount, restaurant, category, source and timestamp against the journal |
| inventory, layout | Item quantities, bar stock counts, placement origins and rotations against the saved layout |
| progression | Learned skill ranks, including action perks, against the catalog and character level |

The [scan](../apps/server/src/world-audit.ts) reports categories and elapsed time. It does not perform repairs. A clean result covers these specific invariants. It cannot establish the fairness of a price or prove a whole building is navigable.

For a dispute, append `wallet ACCOUNT_ID`, `treasury RESTAURANT_ID`, `shift SHIFT_ID` or `ledger ENTRY_ID` to the command. Use the internal ID from the private copy. Results include up to 200 rows in sequence order. If `after` is a number, append that number after the ID for the next page. Monetary values are integer cents. Compare the opening balance, committed changes, receipt source and shift status. Journal writes share the originating transaction. A failed payment leaves neither the balance change nor its journal entry. The journal retains identifiers even after a business closes. Restrict access to both reports and backups. Monitor file growth and keep archived logs private.

## Rehearsals

- `node --test tests/world-history.test.mjs tests/account-roster.test.mjs tests/account-export.test.mjs` exercises [rollback, restore, damaged saves](../tests/world-history.test.mjs), [legacy rosters](../tests/account-roster.test.mjs) and [private exports](../tests/account-export.test.mjs) with disposable files.
- `npm.cmd run replay` runs the [pinned chef recording](../planning/drills/chef-replay.json) against the compiled server. Run the same recording on each candidate build. It covers a plate inspection, a repeated submission, a rejected claim and movement. [The harness](../tools/playtest/shift-replay.mjs) compares response codes and the state hash after every batch. [Negative tests](../tests/shift-replay.test.mjs) check input and state divergence. Use `--record` only after reviewing an intentional behavior change, then review the fixture diff. Never substitute a player log or live save.

These are local restore and replay drills. They do not measure a regional outage or the time needed to recover from an off-site backup.
