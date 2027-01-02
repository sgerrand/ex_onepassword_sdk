# Changelog

## [0.1.4](https://github.com/sgerrand/ex_onepassword_sdk/compare/v0.1.3...v0.1.4) (2027-01-02)


### Bug Fixes

* start faster on Alpine Linux with many CPUs ([0677312](https://github.com/sgerrand/ex_onepassword_sdk/commit/067731218943fbe98345a3ad2dd03a7f8945cac2))

## [0.1.3](https://github.com/sgerrand/ex_onepassword_sdk/compare/v0.1.2...v0.1.3) (2027-01-02)


### Features

* share items through a link ([5e77e7b](https://github.com/sgerrand/ex_onepassword_sdk/commit/5e77e7b1ae571ba3e2ed7cfd430ffd9174d00103))


### Bug Fixes

* load the core when its cache folder cannot be made ([2b412ad](https://github.com/sgerrand/ex_onepassword_sdk/commit/2b412ad3ebc233ea62b8fb87e2b6522ecb7ed4ca))

## [0.1.2](https://github.com/sgerrand/ex_onepassword_sdk/compare/v0.1.1...v0.1.2) (2027-01-01)


### Features

* read and change files in items ([34f685e](https://github.com/sgerrand/ex_onepassword_sdk/commit/34f685ebf09f62ae904f5082ec9844c868e3d05d))


### Bug Fixes

* follow redirects when downloading files ([a513011](https://github.com/sgerrand/ex_onepassword_sdk/commit/a513011d685f2b0ae16351b2e655921497260a4c))

## [0.1.1](https://github.com/sgerrand/ex_onepassword_sdk/compare/v0.1.0...v0.1.1) (2026-12-31)


### Continuous Integration

* add libraries to a draft before making the release public ([b1600a3](https://github.com/sgerrand/ex_onepassword_sdk/commit/b1600a31fdc5f3bd1e6ea0410f7271efd4def434))

## 0.1.0 (2026-12-31)


### Features

* manage items and vaults ([00ca082](https://github.com/sgerrand/ex_onepassword_sdk/commit/00ca0828b97ec5f654c9065facb08582613dc6a3))
* read 1Password secrets through a Rustler NIF ([7896bf4](https://github.com/sgerrand/ex_onepassword_sdk/commit/7896bf4f27b92532879f1d8197578428795b3fb7))
* read groups and manage Environments ([e7da0a7](https://github.com/sgerrand/ex_onepassword_sdk/commit/e7da0a7f1cb81b41d2708df35fc327485e647710))


### Bug Fixes

* keep secrets out of option errors ([c1e54a3](https://github.com/sgerrand/ex_onepassword_sdk/commit/c1e54a3ff4c64bc9e263e90762ffd6185596121e))
* say why a connection to 1Password failed ([f702285](https://github.com/sgerrand/ex_onepassword_sdk/commit/f70228548b56499fbe18fde69daef994b619f11c))


### Performance Improvements

* reuse connections to 1Password ([7f6f2fe](https://github.com/sgerrand/ex_onepassword_sdk/commit/7f6f2fe95a4016bddea631922f96bc4524e9e172))
