# Repository setup and releases

Only songtaogui/OraCLI.jl is published. Do not publish a runtime companion package.

## GitHub configuration

- Enable Actions. CI tests Julia 1.11 and current stable on Linux, macOS, and Windows.
  macOS uses the official `macos-15-intel` runner for predictable x64 coverage;
  Apple Silicon is not part of this matrix and requires separate validation.
- Configure Pages to deploy from the `gh-pages` branch, root directory, after the
  first successful documentation deployment. The development manual is at
  `https://songtaogui.github.io/OraCLI.jl/dev/`; `stable/` appears after a version tag.
- Add a write-enabled repository deploy key and put its private key in the Actions
  secret `DOCUMENTER_KEY`. Documenter and TagBot share this key. Never commit it.
  SSH-based pushes also allow documentation builds to run on TagBot-created tags;
  GITHUB_TOKEN-only tag pushes do not trigger follow-up workflows.
- Activate the repository on Codecov and set its repository upload token as the
  GitHub Actions secret `CODECOV_TOKEN`. Never commit the token.
- Every matrix job validates `lcov.info` and uploads an LCOV artifact before the
  Codecov step. Push/manual runs in the canonical repository upload to Codecov;
  upload errors fail CI. Pull requests still run coverage tests and preserve
  artifacts, but skip Codecov uploads so they do not require repository secrets.
- After configuring Codecov, run CI and check both the upload step and the report
  for that commit on Codecov. Confirm that the README coverage badge shows data.
- Require CI and documentation checks in branch protection after their first run.

Documentation pull requests build without deploying. Deployment is restricted to
push/manual events in the canonical repository. No `pull_request_target` workflow
executes contributor code with privileged secrets.

## Version 1.0.0 and later

1. Review Project.toml, ChangeLog.md, compatibility, license, and AI disclosure.
2. Run the full test matrix, style checks, and documentation build. Review actual
   coverage reports, particularly platform-specific and process-launching code.
3. Register the package/version with JuliaRegistrator when ready for General.
   TagBot only creates tags/releases after registration; manual dispatch is not a
   substitute for registration.
4. Wait for registration to merge and let TagBot create the version tag and release
   for the registered commit. Do not create tags/releases in advance or manually
   retarget them to the latest master commit.
5. Check tag-triggered documentation and the stable manual link after publication.

The initial coverage thresholds are informational, not a claim of 100% coverage.
CI measures all seven source layers without excluding difficult implementation
files. Process-generated Julia/C/Bash artifacts are not a separate coverage target.
