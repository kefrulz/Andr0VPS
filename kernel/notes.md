# Kernel Notes

This repository does not pretend that `beyond0lte` already has a finished upstream postmarketOS device package.

The working assumption is:

- start from the closest public Exynos S10 family package and kernel data
- adapt for `beyond0lte`
- verify boot, storage, and Wi-Fi before chasing polish

Practical source of truth:

- nearby `linux-samsung-beyond1lte` package metadata
- nearby S10-family wiki installation notes
- real boot testing on the S10e hardware

Container impact:

- the nearby family config is already surprisingly close to a usable Docker host
- the main follow-up items are better cgroup coverage, `binfmt_misc`, and modern netfilter support

