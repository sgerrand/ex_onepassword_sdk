# How to release

[Release Mate](https://github.com/release-mate/action) runs
[release-please](https://github.com/googleapis/release-please) on each push to
`main`. It reads the commit messages, so they must follow
[Conventional Commits](https://www.conventionalcommits.org/).

## Set up, once

1. Install the Release Mate GitHub App on this repo.
2. Add two repo secrets: `RELEASE_MATE_CLIENT_ID` and `RELEASE_MATE_PRIVATE_KEY`.
3. Add an environment called `hex`, under Settings, then Environments:
   - Add yourself as a required reviewer. **Without this, releases publish with
     no approval.**
   - Add a secret called `HEX_API_KEY`. The key needs write access to the Hex API.
     Keep it here, not in the repo secrets, so that no other job can read it.

## Each release

1. Merge the release pull request. It holds the new version and the changelog.
   The Release workflow then:
   - tags the release
   - builds the Rust code for each target and adds the files to the GitHub release
   - stops and waits for your approval
2. Run the live tests on the release, as the README shows.
3. Approve the Publish job. It downloads the files, records their checksums,
   checks the package, and publishes it to Hex.

If a build fails, nothing is published. Re-run the failed jobs.

If only publishing fails, re-run that job. You can also run the Publish workflow
by hand and give it the tag.

## Try the builds first

To check that every library still builds, run the Release workflow by hand:

```sh
gh workflow run release.yml
```

This makes no release and publishes nothing. It is worth doing after a change to
the Rust code or the build script, because a release is tagged before its
libraries are built.

## Checksums

The Hex package has a file with the checksum of each library. With that file, Mix
downloads the library and checks it. A copy of this repo has no such file, so Mix
builds the Rust code from source.

Never replace files on a GitHub release after you publish to Hex. The checksums
would no longer match, and installs would fail.
