# Contributing

Thank you for helping. Bug reports, fixes and improvements are all welcome.

## Public domain

This repository is in the public domain (see [`LICENSE.md`](LICENSE.md)). Contributions must be released into the public domain on the same terms. Please don't add files under the MIT, GPL or any other license.

## Sign-off

Every commit in a pull request must carry a sign-off line with your name and the email address of the commit's author:

```
Signed-off-by: Your Name <you@example.com>
```

`git commit -s` adds it from your `user.name` and `user.email`. To add it to commits you have already made on your branch, run `git rebase --signoff master` and push again. Sign-off is a line of text; it needs no GPG or ssh key.

By signing off you certify the [Developer Certificate of Origin 1.1](https://developercertificate.org/): that you wrote the change or otherwise have the right to submit it. You also release your contribution into the public domain, under the terms in `LICENSE.md`.

A check on each pull request looks for the line and reports any commit that lacks it.

## Where changes go

- `sts/` is the NIST code as NIST shipped it, known errors included. Please don't change it.
- Fixes and improvements go in `sts-fast/`. With `-nist` and valid input, `assess-fast` must write the same files under `experiments/` as `sts/assess`; `AGENTS.md` shows how to compare the two.
- `sts-fast/README.md` lists every way `assess-fast` behaves differently from `sts/assess`. Please add to that list when you change behavior.
