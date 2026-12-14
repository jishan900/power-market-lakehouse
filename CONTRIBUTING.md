# Contributing

## Branches
- `master` is always deployable. Never commit directly to it.
- Create a branch per change: `feat/<topic>`, `fix/<topic>`, `docs/<topic>`, `ci/<topic>`.

## Commits
Use Conventional Commits:
- `feat:` new functionality
- `fix:` bug fix
- `docs:` documentation only
- `ci:` workflows and pipelines
- `chore:` tooling and housekeeping

## Local checks before pushing

    ruff check src/ scripts/
    databricks bundle validate --profile <your-profile>
    git status        # no .env, no data files, no account IDs or hostnames

Test a change in your own dev target first:

    databricks bundle deploy --profile <your-profile>
    databricks bundle run bronze_load --profile <your-profile>

## Pull requests
1. Push your branch and open a PR into `master`.
2. Fill in the PR template.
3. These checks run on every PR:
   - **CI**: `ruff check` on the Python code
   - **Bundle validate**: `databricks bundle validate` for staging and prod
   - **AI PR review**: Claude on Amazon Bedrock comments on the diff. A person checks every finding; the AI can be wrong.
4. CI and Bundle validate must be green before merge.
5. Merge with "Squash and merge" and delete the branch.

## After merge
- GitHub Actions deploys to **staging** and runs the refresh job as a smoke test.
- **Prod** is deployed only after a reviewer approves the `prod` environment in GitHub.
- Never deploy staging or prod from a laptop.

## Secrets
Never commit secrets, data files, account IDs or workspace URLs (this repository is public).
Use GitHub secrets, the Databricks CLI profile or `.env` (ignored by git).
