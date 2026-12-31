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
4. Turn on release immutability in the repo settings. GitHub then locks each
   release when it becomes public, so nobody can swap its files.

## Each release

1. Merge the release pull request. It holds the new version and the changelog.
   The Release workflow then:
   - tags the release and makes a draft on GitHub, which only maintainers can see
   - builds the Rust code for each target, and runs each library on that kind of
     machine
   - adds the files to the draft
   - makes the release public, which locks it
   - stops and waits for your approval
2. Run the live tests on the release, as the README shows.
3. Approve the Publish job. It downloads the files, records their checksums,
   checks the package, and publishes it to Hex.

If a build or its check fails, the release stays a draft and nothing is published. Re-run the
failed jobs. If the code needs a fix, delete the draft and release a new version,
because the tag already exists.

If only publishing fails, re-run that job. You can also run the Publish workflow
by hand and give it the tag.

## Try the builds first

To check that every library still builds and works, run the Release workflow by hand:

```sh
gh workflow run release.yml
```

This makes no release and publishes nothing. It is worth doing after a change to
the Rust code or the build script, because a release is tagged before its
libraries are built.

## Updates to 1Password's core

The Update core workflow looks for a new release of 1Password's core each week,
and opens a pull request with it. Run the live tests on that branch before you
merge it, because CI cannot sign in to 1Password.

To look for one now:

```sh
gh workflow run update-core.yml
```

GitHub turns off weekly runs after 60 days with no activity in the repo. You can
turn them on again in the Actions tab.

## Checksums

The Hex package has a file with the checksum of each library. With that file, Mix
downloads the library and checks it. A copy of this repo has no such file, so Mix
builds the Rust code from source.

The files on a public release must never change. The checksums would no longer
match, and installs would fail. Release immutability makes sure of this.

Do not delete a public release to try again. GitHub does not let you use its tag
name a second time. Release a new version instead.
