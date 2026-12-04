# Third-party notices

## Radiance / hfget.sh

`scripts/hfget.sh` is vendored, with minor path-independent use only, from the Radiance
project:

- Upstream: <https://codeberg.org/StillDeadcode/radiance>
- Source file: `scripts/hfget.sh`
- Copyright: the Radiance contributors
- License: Apache License 2.0

A copy of the license is in [`licenses/Apache-2.0.txt`](licenses/Apache-2.0.txt).

The wrappers in `scripts/` and the catalog in `models/catalog.json` are original to this
workspace. Recipes are downloaded from the upstream Radiance repository by
`scripts/sync-recipes.sh` and are not committed here.
