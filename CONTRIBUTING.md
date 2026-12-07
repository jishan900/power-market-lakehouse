# Contributing

## Branches
- `master` is always deployable. Never commit directly to it.
- Create a branch per change: `feat/<topic>`, `fix/<topic>`, `docs/<topic>`.

## Commits
Use Conventional Commits:
- `feat:` new functionality
- `fix:` bug fix
- `docs:` documentation only
- `chore:` tooling and housekeeping

## Pull requests
1. Push your branch and open a PR into `master`.
2. Fill in the PR template.
3. CI checks must pass before merge.
4. Merge with "Squash and merge".

## Local checks before pushing
    databricks bundle validate --profile <your-profile>
