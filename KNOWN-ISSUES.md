# Known issues

filharmony and filosophy are experimental. They were written for one private test network (Lotus 1.39.1, network version 29, 512 MiB sectors, a handful of sectors). Since December 2026 they also run on calibnet, sealing 32 GiB sectors and proving them with Window PoSt (`CALIBNET.md`). This file lists what is known to be unverified, missing or rough. It is not complete.

## Never exercised on a real chain

- **Mainnet, 64 GiB sectors, block production on calibnet.** Nothing here has run on mainnet or with 64 GiB sectors. On calibnet, sealing and Window PoSt of 32 GiB sectors work; winpost has not produced blocks there yet.
- **Window PoSt with several partitions.** A deadline with more than three partitions is proven in batches of three, one proof and one message per batch. This is tested against a fake node only; the live miner has never had more than one partition in a deadline. In particular, one `fm-wpost` call over the sectors of several partitions is assumed to give the proof the chain expects for that batch.
- **The partition limit and the recovery cutoff** were checked against go-state-types and the Go specs-actors (v8), not against the current Rust builtin-actors.
- **The parent-grinding guard** in winpost follows Lotus's slash filter by miner address (is a block of ours in the parent tipset), not by block CID.
- **Initial pledge** for a sector is asked from the node with the whole sector counted as verified (FIP-0118). If that is wrong it over-sends collateral, up to `max_pledge_fil`.
- **A message whose nonce another message took** is detected by the text of the Lotus error ("NOT a valid replacement message"). Another Lotus version may word it differently; the message then stays `pending` until looked at by hand.

## GPU and large sectors

- **GPU proving is new and has only been run on a small card with 512 MiB sectors.** The fm-* binaries are CPU builds unless made with `make FEATURES=cuda`. The CUDA kernels are compiled for compute capability 7.5, 8.0 and 8.6; an older card needs `EC_GPU_CUDA_NVCC_ARGS` at build time (filosophy's README).
- **A GPU build falls back to the CPU without failing** when it can't use the card (no kernel for it, out of memory, held by another process). The proof is still valid, only slow. The job record then carries `gpu_fallback` with the library's warning, taken from the job's log; nothing stops or alerts. The reply's `gpu` field names the build, not what ran.
- **The daemons don't arbitrate the GPU.** The proofs library does, with lock files in the temp directory: a PoSt takes the GPU from a running sealing proof, which finishes on the CPU. That only works if all daemons of a host see the same `TMPDIR`. Two sealing steps never overlap (one heavy step at a time per sealer), but several sealers on one host are not coordinated.
- **No disk or memory check before a step.** A 32 GiB sector needs about 600 GB while it seals and PC1 about 64 GB of RAM plus the 56 GiB parent cache; a step that runs out fails hours in. `filosophy/scripts/check-host.sh` checks a machine once, by hand.
- **One storage path per sealer.** Layers, trees and the sealed replica share `data_dir`; there is no separate scratch and long-term storage.
- **Fees are set once.** A message is priced by the node when it is sent and never re-priced. If the base fee rises above it, it stays `pending`; the way out is by hand (`lotus mpool replace`), not by sending the step again.

## Security

- **The control protocol is plain HTTP** with a bearer token. Keep it on loopback or a unix socket. To another host it needs https in front, or `allow_lan_http` on a network you trust with the token.
- **mcp and web have no TLS.** web refuses a non-loopback address without a token, and mcp likewise, but the token then crosses that network in clear unless you put a TLS proxy in front.
- **mcp asks for `confirmed: true` on tools a daemon marks** as spending or destructive, and on a fixed list of names (pause, remove, abort, cancel) for daemons too old to mark them. A new destructive tool in an old daemon would slip through: update daemons and front ends together.
- **Anything with the daemon's token can run every tool of that daemon**, including the ones that spend. There are no per-tool permissions.
- **No audit.** The message allowlist (only the miner's own actor, only the methods a daemon needs, never the genesis miner) and the FIL caps in the configs are the safety net, and they are as unaudited as the rest.

## Operations

- **The repos must be checked out side by side** (see the README). `go install` of a single daemon does not work, because the daemons import `common` through a `replace` directive.
- **Linux only**: process groups, `/proc` and `flock` are used directly.
- **`go-state-types` is pinned to a pre-release** (`v0.20.0-dev`).
- **`filharmony-nicommit` must run on wdpost's host.** It checks the sector files in the directories wdpost reports, by path. winpost's directories are not checked.
- **Finality is a configured number of epochs** (`finality_epochs`, default 30) before `finalize` and `snap_finalize` delete what can't be rebuilt. Mainnet finality is 900 epochs.
- **Sectors sealed with an earlier version** keep no proof and no sector-key commitment in their record. If their commit or update is reorged out before finalize, the step is refused with a message and has to be repaired by hand; newer sectors are stepped back automatically.
- **Job records are files, read on every listing**, newest first up to the asked limit. Start-up keeps the newest 2000 and deletes older ones.
- **Front ends cut calls off**: web after 15 s for a daemon's read-only tools and 2 minutes for the chain views, mcp after 2 minutes for read-only tools, both after 30 minutes for the rest. A call cut off is not undone; look before running it again.
- **winpost does not mine on a chain that is behind the clock.** It refuses a base older than 3 minutes, so after a network-wide pause that leaves block timestamps behind, it stays idle until the chain has caught up. wdpost keeps proving through that.
- **Upgrades are manual**: stop a daemon by its restart rule (README), rebuild, start. State files gain fields between versions and are not migrated back.

## Tests

- The daemons are tested against a fake Lotus node (`common/testchain`) that implements only what the tests need. It does not check proofs, gas, nonces across senders or actor rules beyond a few (the three-partition limit, sector number reuse).
- Real proofs are generated only for 2 KiB sectors.
- `fm-check`'s handling of a panic inside the proofs library is tested through a helper, not by making the library panic.
- The web page's JavaScript has no unit tests; it was syntax-checked and loaded once in a headless browser.
