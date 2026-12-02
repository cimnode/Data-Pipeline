# Data-Pipeline

An open, modular, zero-dependency ETL framework for Linux driven by `systemd` `.path` units and POSIX shell scripts. Data arrives in a node's `inbox/`, is atomically claimed and transformed in-place by an executable, and is routed either to the next node or to a `debug/` directory on failure.

## Directory Layout

Each node under `/opt/pipeline/<node>` isolates incoming, active, and failed files into separate subdirectories so `systemd`'s `DirectoryNotEmpty=` trigger never loops on working directories:

```text
/opt/pipeline/
├── bin/
│   └── runner.sh
├── 00001/
│   ├── inbox/   # Watched by pipeline-00001.path (DirectoryNotEmpty=)
│   ├── proc/    # Files actively being processed
│   └── debug/   # Dead-letter directory for failed files
└── 00002/
    ├── inbox/
    ├── proc/
    └── debug/
```

## Key Design Guarantees

* **Zero Dropped Events (`DirectoryNotEmpty=` + `Type=oneshot`):** Using `DirectoryNotEmpty=` on `inbox/` paired with a `Type=oneshot` service ensures that if new files arrive while `runner.sh` is running, `systemd` immediately re-triggers the service once the active batch finishes.
* **Burst Resilience (`TriggerLimitIntervalSec=0`):** Prevents `systemd` from entering a `failed` start-limit state during high-volume file bursts.
* **Atomic File Claiming & Safe Quoting:** `runner.sh` restricts scans to top-level non-hidden files (`-maxdepth 1 ! -name ".*"`), safely handles spaces or special characters in filenames, and claims files with `mv` before invoking the processor executable.
* **Partial-Write Protection:** Upstream producers should write data to a hidden temporary file (e.g., `/opt/pipeline/00001/inbox/.payload.tmp`) and atomically `mv` it to `payload.csv` once writing completes. `runner.sh` ignores dotfiles until they are renamed.
* **Reliable No-Op Executable:** Uses `/bin/true` instead of the shell built-in `:` for pass-through/routing nodes.

## Installation

1. Run the setup script as `root` from the directory containing the repository files:
   ```bash
   sudo sh setup.sh
   ```
2. Test the pipeline by dropping a file into node `00001`:
   ```bash
   touch /opt/pipeline/00001/inbox/test.txt
   ls -la /opt/pipeline/00002/inbox/
   ```
