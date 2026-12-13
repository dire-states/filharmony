# Calibnet with 32 GiB sectors: runbook

How to take a fresh machine from nothing to a miner on the Filecoin calibration network that seals a real 32 GiB sector and proves it every day, with the proofs on a GPU. It is written to be followed step by step, by a person or by an AI coding agent, without other context.

> **Experimental.** None of this has been run on calibnet before. Expect to find mistakes in the software and in this text; step 9 says what to bring back. Calibnet FIL has no value, which is the point of doing it here first.

What is covered: sealing, proving a sector on chain, and the daily Window PoSt. **Block production (winpost) is not covered yet**: keep it paused. Producing blocks on a public network can be slashed for a mistake, its guards are the least tested part, and the precedence of the winning proof on the GPU is not finished. This file will gain a step for it.

Rules that hold throughout:

- Never print, log or paste a token. Token files are created by commands that write straight into the file.
- A message that is `pending` is never sent again by hand. Ask the same tool again: it waits for the message it already sent.
- Stop at the first failed message or failed job and find out why before going on. Every chain step here spends test FIL and some cannot be undone.
- Restart rules: the sealer only when no job runs (`job_list`), wdpost only while none of the miner's deadlines is open, the rest any time.

## 1. Machine

For one 32 GiB sector in flight:

| | Minimum |
|---|---|
| CPU | 8+ cores with SHA extensions (any Zen, recent Intel) |
| RAM | 128 GB (PC1 holds two 32 GiB layers and wants the 56 GiB parent cache in memory) |
| Disk | NVMe: about 600 GB for the sector while it seals, plus about 170 GB for proof params and parent cache |
| GPU | NVIDIA, 10 GB or more, compute capability 7.5 or newer (RTX 20-series and later) |
| OS | Linux, Go 1.27.3+, Rust through `rustup`, the CUDA toolkit (`nvcc`) matching the driver |
| Node | a synced calibnet Lotus node (1.39.x, network version 29) you can get a `sign` token from |

Install what is missing (Debian/Ubuntu names):

```sh
sudo apt install build-essential pkg-config libhwloc-dev jq curl git python3 openssl
sudo apt install nvidia-cuda-toolkit     # nvcc; must fit the installed driver (CUDA 12.4 needs driver 550+)
nvcc --version && nvidia-smi
```

## 2. Clone and check

Pick a root directory on the NVMe. The repos must sit side by side exactly like this; `clone-all.sh` does it.

```sh
mkdir -p /nvme/fil && cd /nvme/fil            # your root
git clone https://github.com/dire-states/filharmony.git
cd filharmony && ./clone-all.sh               # the seven daemon repos here, filosophy next to this directory
mkdir -p run/data
../filosophy/scripts/check-host.sh run/data   # every line must end in OK
```

`check-host.sh` only reads. If a line says SHORT or MISSING, fix that first.

## 3. Build

```sh
make -C ../filosophy FEATURES=cuda                      # the fm-* proving binaries, GPU build, into filosophy/bin
mkdir -p ../filosophy/run && ln -s ../../filharmony/run/params ../filosophy/run/params
make -C ../filosophy params SIZES="2048 34359738368"    # 2 KiB (tests) and 32 GiB proof params: about 110 GB, takes a while
make                                                    # the daemons, into <repo>/bin
make test                                               # optional, a few minutes; seals real 2 KiB sectors
```

## 4. Bench off chain

Seal one 32 GiB sector with fixed randomness. Nothing touches the chain. This is the test of the machine and of the GPU build, and it takes hours.

```sh
cd ../filosophy
export FIL_PROOFS_PARAMETER_CACHE=$PWD/../filharmony/run/params
export FIL_PROOFS_PARENT_CACHE=$PWD/../filharmony/run/parents
export FIL_PROOFS_USE_GPU_COLUMN_BUILDER=1 FIL_PROOFS_USE_GPU_TREE_BUILDER=1
export FIL_PROOFS_USE_MULTICORE_SDR=1    # PC1 on several cores; without it single-threaded, 7-9 h instead of about 3
BENCH_DIR=$PWD/../filharmony/run/bench scripts/bench-seal.sh 8 2>&1 | tee bench-8.txt
```

In a second terminal, watch `nvidia-smi -l 5` and `free -g`.

What to expect and check:

- **Order of magnitude** (not measured by us; from what such hardware usually does): PC1 3 to 5 hours on CPU, PC2 10 to 30 minutes with the GPU, C2 10 to 30 minutes with the GPU (hours without), Window PoSt and Winning PoSt seconds to a few minutes.
- **The GPU is really used.** During `fm-pc2`, `fm-c2`, `fm-wpost` and `fm-winpost`, `nvidia-smi` must show the process and memory in use. A GPU build that cannot use the card does not fail: it carries on with the CPU. The bench prints `^ GPU not used: …` under such a step; that line must not appear. If it does, read `run/bench/8/<step>.log`.
- **`{"verified":true}`** after `fm-c2`, and no step fails.
- **Time `fm-winpost`.** Each proof is a new process that sets the GPU up before it proves. On the one small card this was tried on, that made the winning proof slower than on the CPU. Note the `fm-winpost` and `fm-wpost` times in the report: block production later needs the winning proof well inside 30 seconds.
- The report is `run/bench/8/report.txt`: time and peak memory per step. Keep it.

The bench leaves a finalized sector in `run/bench/8` (about 33 GB). Delete the directory when done.

## 5. Tokens and configs

```sh
cd ../filharmony
chmod 700 run/tokens
( umask 077; for t in wdpost winpost sealer-host1; do openssl rand -hex 32 > run/tokens/$t; done )
```

The node token: on the Lotus node, `lotus auth create-token --perm sign > <file>` and copy that file to `run/tokens/node`, mode 0600; `--perm read` into `run/tokens/node-read` for the front ends. Do not display either.

Copy each example config and edit it. Every example ends with a block that lists the calibnet changes.

```sh
mkdir -p sealer/run wdpost/run winpost/run common/run web/run
cp sealer/conf/sealer.example.toml   sealer/run/sealer-host1.toml
cp wdpost/conf/wdpost.example.toml   wdpost/run/wdpost.toml
cp winpost/conf/winpost.example.toml winpost/run/winpost.toml
cp common/conf/ctl.example.toml      common/run/ctl.toml
cp web/conf/web.example.toml         web/run/web.toml                 # optional: the web UI
```

In all of them: `network = "calibrationnet"`, `api_url` of your node (plain http to another host needs `allow_lan_http = true` and a network you trust with the token), and the front ends' `token_file` pointing at `node-read`. Then:

- **sealer:** `seal_proof = 8`, `finality_epochs = 900`, `max_sectors = 1`, `data_dir = "<root>/filharmony/run/data/miner"`, and the `[tasks]` block at the end uncommented. Keep `FIL_PROOFS_USE_MULTICORE_SDR = "1"` in its `env` line: the bench in step 4 ran with it, and without it PC1 takes 7-9 hours instead of about 3.
- **wdpost and winpost:** `sectors_dirs = ["<root>/filharmony/run/data/miner/sectors"]`, the `[tasks]` block uncommented; winpost also `propagation_delay = "10s"` and `enabled_at_start = false`.
- Leave `[miner] actor` empty for now. Do not set `follow_sync_state`.
- Leave `TMPDIR` alone, or give every daemon the same one: the proofs library keeps its GPU lock files there, and a PoSt takes the GPU from a sealing proof only if both look in the same place.

## 6. Start, read-only

Each daemon runs from its repo directory and logs to a file. Nothing is sent to the chain by starting them.

```sh
for d in sealer:sealer-host1 wdpost:wdpost winpost:winpost web:web; do
  ( cd ${d%%:*} && setsid nohup bin/filharmony-${d%%:*} -config run/${d##*:}.toml >> run/${d%%:*}.log 2>&1 & )
done
alias fh="$PWD/common/bin/fhctl -config $PWD/common/run/ctl.toml"
fh status
```

`fh status` must show the node reachable and healthy on `calibrationnet`, version 29, and for the sealer `task_binaries_present`, `seal_proof` 8 and the `task_env` names. `proof_params_present` only says that some params are there, not that they are the 32 GiB ones: the bench in step 4 is what proved those. "No miner actor configured" and "winpost: block production is off" are expected at this point. Stop a daemon with SIGINT (`pkill -INT -f '^bin/filharmony-sealer '`).

## 7. On chain

Each step names what it spends. After each, check the result before the next.

1. **Wallet.** On the node: `lotus wallet new bls`. This one key is owner and worker. Fund it from a calibnet faucet (search "Filecoin calibration faucet"; ChainSafe and Zondax run one each). A 32 GiB sector's pledge is asked from the node later; have a few FIL more than that. `lotus wallet balance <addr>`.
2. **Create the miner** (spends: a small creation deposit and gas). `fh miner_create '{"worker":"<t3 address>"}'`. The reply has the new actor, like `t0123456`. A `pending` reply means: ask again later, do not resend.
3. **Set the actor** in every config (`[miner] actor`, and `[assembly.miner] actor` in ctl and web) and restart all daemons. `fh status` now shows the actor; wdpost must be `enabled` and healthy. Leave winpost paused.
4. **Seal.** `fh sector_create`, then follow `fh sector_status '{"sector":0}'`, which always names the next step:
   `sector_run {"sector":0,"step":"ap"}` → `sector_get_ticket` → `sector_run … "pc1"` (hours) → `sector_run … "pc2"`.
   A `sector_run` returns a job id; `fh job_wait '{"id":"…","timeout_seconds":3600}'` waits for it. The ticket is good for about 30 hours; pre-commit before the epoch `precommit_by` in the status.
5. **Pre-commit** (spends: the pre-commit deposit, locked). `sector_status` now shows a `quote`: the deposit the node asks and the cap it is held against. If `over_cap` is true, raise `max_precommit_deposit_fil` in the sealer config and restart the sealer (no job is running now), then `fh sector_precommit '{"sector":0}'`.
6. **Wait for the seed:** 150 epochs (75 minutes) after the pre-commit landed, plus 6. `fh sector_get_seed '{"sector":0}'` refuses until then.
7. **Prove:** `sector_run … "c1"`, then `"c2"` (GPU). The finished job (`fh job_status '{"id":"…"}'`) must have `"gpu":"cuda"` in its result and no `gpu_fallback` field: that field is the proofs library saying it worked on the CPU instead.
8. **Prove-commit** (spends: the initial pledge less the deposit, locked for the sector's life). Read the new `quote` in `sector_status`, set `max_pledge_fil` from it if it is over, then `fh sector_prove_commit '{"sector":0}'`. The sealer refuses unless wdpost is running and proving this miner: a sector that is not proven at its first deadline faults.
9. **First Window PoSt.** `fh miner_sectors` shows the sector's deadline and when it opens (`opens_in`; a deadline is a 30-minute window, once every 24 hours). When it has opened: `fh wdpost_recent` must show the deadline `submitted` and the message included with exit code 0; `fh miner_sectors` then shows the sector `active`. wdpost's job records are in its `state_dir/jobs/`; the newest `fm-wpost` record must have no `gpu_fallback` either.
10. **Finalize** only after 900 epochs (7.5 hours) on top of the prove-commit: `fh sector_run '{"sector":0,"step":"finalize"}'` refuses before that. It deletes the layers and the unsealed copy; about 33 GB stays.

The machine now has to stay up: the sector must be proven every day in its window, or it faults and the pledge is at risk.

## 8. If something goes wrong

- **A step failed:** `fh sector_status` has `last_error`; the job's log is `<data_dir>/jobs/<id>.stderr.log`. A failed local step (pc1, pc2, c1, c2) is simply run again.
- **A message stays `pending`:** the base fee may have risen above what it was priced at. Look at it on the node (`lotus mpool pending --local`); `lotus mpool replace --auto <from> <nonce>` re-prices it. Then ask the tool again; do not send the step again.
- **"the node is not synced":** the node's head is more than 3 minutes old. Fix the node; do not set `follow_sync_state`.
- **Window PoSt missed or `all_faulty`:** `fh sector_run '{"sector":0,"step":"check"}'` tests whether the sector can be proven from the files; wdpost declares recoveries itself once it can.
- `KNOWN-ISSUES.md` lists what is known to be rough.

## 9. What to bring back

Open an issue on the repo concerned (github.com/dire-states) or keep a notes file, with:

- the bench report, and the time of every on-chain step;
- for PC2, C2, Window PoSt: GPU or CPU, with the evidence (`nvidia-smi`, the log line);
- peak RAM and peak disk use while sealing;
- FIL spent: creation deposit, pre-commit deposit, pledge, fees;
- every place where this runbook, a README or an error message was wrong or unclear.
