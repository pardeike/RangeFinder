# Project workflow

- Run `env -u RIMWORLD_MOD_DIR ./scripts/build-quiet.sh` for the local Release build and all checks. It never deploys.
- Set `RIMWORLD_MOD_DIR` to the RimWorld 1.7 `Mods` directory to also deploy and create the ZIP. A running game stops the deployment.
- The command prints `ok`, or the failed step and the log path.
- Keep the released 1.6 and older payloads unchanged. Put new resources under `1.7/`.

- Deployment preserves existing older-version DLLs and shared resources. A missing, changed or additional frozen file stops deployment.
