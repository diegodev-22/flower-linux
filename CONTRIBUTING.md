# Contributing

## GitFlow

| Branch | Start from | Pull request target |
| --- | --- | --- |
| `feature/<topic>` | `develop` | `develop` |
| `release/<version>` | `develop` | `main`; bring the release changes back to `develop` |
| `hotfix/<topic>` | `main` | `main` for urgent production fixes; bring the fix back to the active release branch or `develop` |

`main` tracks releases. Tag releases on `main` after approval, and keep `develop` synchronized with released fixes. Do not commit ordinary desktop work directly to `main`, rewrite published history, or force-push shared branches.

Use [Conventional Commits](https://www.conventionalcommits.org/), for example `feat(profile): add a host override for touchpad settings`. Keep documentation, comments, branch names, and commit messages in English.

Before opening a pull request, validate the profile, exercise the installer in a disposable home for installation changes, review the staged diff, and run a secret scan. Use an isolated session for visual or hardware checks. Keep host overrides, account data, private paths, logs, backups, and unlicensed assets outside the repository.
