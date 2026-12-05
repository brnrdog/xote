# [7.3.0-beta.1](https://github.com/brnrdog/xote/compare/v7.2.0...v7.3.0-beta.1) (2026-12-05)


### Bug Fixes

* **hydration:** hydrate reactive text that was empty on the server ([2d4d161](https://github.com/brnrdog/xote/commit/2d4d16132a61bde06da78030cfbf101ca57e9762))
* **ppx,view:** harden bare-child coercion, widen read detection, warn on ppx ABI mismatch ([27fc5d0](https://github.com/brnrdog/xote/commit/27fc5d03dd121eae5047af71878854efd86c39d5))
* **ppx:** close silent-reactivity gaps and fail fast on ABI mismatch ([91f57c4](https://github.com/brnrdog/xote/commit/91f57c4aee5b95001e49cccd110008304d9d6569))
* **ppx:** decompose control-flow branches when the condition is not reactive ([5628084](https://github.com/brnrdog/xote/commit/5628084eb36663c9606c584f5f80fd61a9bfcea7))
* **ppx:** decompose fragment bodies so nested reactive regions stay independent ([d27a1a4](https://github.com/brnrdog/xote/commit/d27a1a4a2954af51e2e6eaaca9fad804c077e3d1))
* **ppx:** decompose render callbacks so their bodies are treated as node position ([cd48499](https://github.com/brnrdog/xote/commit/cd4849907089696282eb31dc6a67263a2e89a692))
* **ppx:** don't double-thunk values already written as functions ([219f897](https://github.com/brnrdog/xote/commit/219f89725bcdb1baad1d34ce7917cc1c61cdd8e2))
* **ppx:** harden install path and CI for the prebuilt binaries ([e814d2c](https://github.com/brnrdog/xote/commit/e814d2cc2ab3a1986b918a17d9c5edd01fa1c9b5))
* **ppx:** harden install path and CI for the prebuilt binaries ([8ca3364](https://github.com/brnrdog/xote/commit/8ca3364e772e27de4e62f07f578f3a1edb4907ef))
* **ppx:** only thunk eager signal reads, not reads deferred in lambdas ([3149c2f](https://github.com/brnrdog/xote/commit/3149c2fc14de13f64609950603baf5250010a5be))
* **ppx:** reach JSX wherever it appears, including helper functions ([b7855de](https://github.com/brnrdog/xote/commit/b7855de109995cb534fbf184df01770459f1c9fc))
* **ppx:** recognize namespaced value components and decompose JSX in container props ([34b3458](https://github.com/brnrdog/xote/commit/34b34585c783ac7255eed97392b1572b9afeeadf))
* **ppx:** stop nested .gitignore from stripping prebuilt binaries out of the npm tarball ([86c7588](https://github.com/brnrdog/xote/commit/86c7588eb4f9683e0c4f109c52175a4784ff2529))
* **ppx:** track local reactive helpers so hidden reads stay fine-grained ([648233c](https://github.com/brnrdog/xote/commit/648233c580b399f92d1575b561123c83f7f93386))
* **view:** re-coerce non-scalar View.child thunks on every run ([6bccab0](https://github.com/brnrdog/xote/commit/6bccab0112c5ca4d6c9599dc62c917c925572ea9))


### Features

* add derived resources (map, map2, map3, all, chain) ([21f8091](https://github.com/brnrdog/xote/commit/21f80918aa9ddf4fd9d8a412296c60e61ddcd4f1))
* add View.Suspense.pending and Resource.hold ([da770bb](https://github.com/brnrdog/xote/commit/da770bbf811606b3021a066ae47a19c03de12b37))
* **async:** add experimental Xote.Async ([de5c327](https://github.com/brnrdog/xote/commit/de5c327f73094b450a39ee190eb8edf43dbb14f0))
* **async:** fetch failed values again on boundary retry ([607c9df](https://github.com/brnrdog/xote/commit/607c9dfda52238ba39ba2a563fd6034f487873f9))
* **ppx:** add [@xote](https://github.com/xote).component component-level annotation ([1c10e77](https://github.com/brnrdog/xote/commit/1c10e77e94dfe85d856b43ef5b24b8d46148477b))
* **ppx:** add [@xote](https://github.com/xote).component for fine-grained components ([26ca857](https://github.com/brnrdog/xote/commit/26ca8578c19fd4512ab8184edfce37dc0c72f757))
* **ppx:** add `[@xote](https://github.com/xote).component` for fine-grained components ([cd6b4d1](https://github.com/brnrdog/xote/commit/cd6b4d16ce38abb243fd739df3a3f0a75982bdc7))
* **ppx:** alias-aware signal detection in tracked-block ppx ([54ef22c](https://github.com/brnrdog/xote/commit/54ef22c95b124e3cd59bef99c39e91264be400e7))
* **ppx:** count Async.isPending as a signal read ([be9ac1d](https://github.com/brnrdog/xote/commit/be9ac1d77abe71707658e6ea27c4386213422328))
* **ppx:** fine-grain JSX wherever it appears, including helper functions ([4638c91](https://github.com/brnrdog/xote/commit/4638c91d3d70a23f08a6858a2085e00788df65fd))
* **ppx:** fine-grain JSX wherever it appears, including helper functions ([d631140](https://github.com/brnrdog/xote/commit/d631140d65a5bfe35a519f4240a722e5be3f4aa9))
* **ppx:** make the tracked ppx production-ready and opt-in ([bac136a](https://github.com/brnrdog/xote/commit/bac136a7da33fee8c55a4361ea91391d57e05f7f))
* **ppx:** prototype fine-grained tracked-block compilation ([d591b8e](https://github.com/brnrdog/xote/commit/d591b8ea733403a8fbc598a1fffbbaeeff0c9758))
* **ppx:** ship prebuilt binaries so [@xote](https://github.com/xote).component needs no toolchain ([0f3d1b4](https://github.com/brnrdog/xote/commit/0f3d1b46eb4a28009dfbb2216d59028a2d55b07f))
* **ppx:** ship prebuilt binaries so `[@xote](https://github.com/xote).component` needs no toolchain ([59672b2](https://github.com/brnrdog/xote/commit/59672b2f222238e2a7e560f6fbbcc7d3d4149a73))
* **ppx:** ship prebuilt per-platform binaries and make [@xote](https://github.com/xote).component the standard setup ([92dd208](https://github.com/brnrdog/xote/commit/92dd2086772e37f1aeabb73b43ad975d76058d31))
* **ppx:** track only the condition in tracked control flow ([f2639f3](https://github.com/brnrdog/xote/commit/f2639f3f585ce4afd3d8d5f39e593b32467858db))
* **view:** add tracked() auto-tracked reactive block ([6697c80](https://github.com/brnrdog/xote/commit/6697c809d4b18ca04b2aece14c4eccf768fd9a4a)), closes [brnrdog/rescript-signals#34](https://github.com/brnrdog/rescript-signals/issues/34)
* **view:** add tracked() for auto-tracked reactive blocks ([2427c6b](https://github.com/brnrdog/xote/commit/2427c6bbb15a205fed42869b0c8f45c61e5a37d8))
* **view:** add tracked() for auto-tracked reactive blocks ([ae5c4e9](https://github.com/brnrdog/xote/commit/ae5c4e97d67abc369bc5bd127fe40953ba2d043b))
* **view:** coerce bare JSX children so value primitives are optional ([8b67a43](https://github.com/brnrdog/xote/commit/8b67a4387cb175dcd5517d1ab2154b30a8a541b9))
* **view:** coerce bare JSX children so value primitives are optional ([0721b84](https://github.com/brnrdog/xote/commit/0721b84085768d26f2432090492caacef30f59b0))
* **view:** coerce bare JSX children so value primitives are optional ([1586ef6](https://github.com/brnrdog/xote/commit/1586ef64af02e6dfbdfef9fff1589394fecf7a28))


### Performance Improvements

* **jsx:** walk only the props an element was given ([ac141b1](https://github.com/brnrdog/xote/commit/ac141b1f3094048b259ffaf16b59929fbffbb09a))
* **render:** own state per region and clone repeated shapes ([f0798d4](https://github.com/brnrdog/xote/commit/f0798d45880d6572dcb9774c28a66a7ac79fd1a7))
* **render:** update reactive text in place ([076774d](https://github.com/brnrdog/xote/commit/076774daadc183ea248c9ac7ca64dc44167b9516))

# [7.2.0](https://github.com/brnrdog/xote/compare/v7.1.0...v7.2.0) (2026-11-02)


### Bug Fixes

* **context:** keep effects and boundaries to their own subtree ([cf2cec7](https://github.com/brnrdog/xote/commit/cf2cec73f384ae51ef3505677572d2a919ba82b7))


### Features

* add devtools for xote apps ([8fc5cd1](https://github.com/brnrdog/xote/commit/8fc5cd178e621bbd3eca326ba6d4ec3fe8269661))
* add Resource and View.Suspense ([#173](https://github.com/brnrdog/xote/issues/173)) ([32ce93e](https://github.com/brnrdog/xote/commit/32ce93e2eafbcbc3d33aab70d096b4a2242c0b33))
* **context:** add Context for values scoped to a subtree ([edd5192](https://github.com/brnrdog/xote/commit/edd5192d6ca89b5e76a62de60ba2cb94d77bc0b6))
* **view:** add element refs, onMount and onCleanup ([#170](https://github.com/brnrdog/xote/issues/170)) ([80e91d1](https://github.com/brnrdog/xote/commit/80e91d107480f4a1f152dd52ebe671199bc1a496))
* **view:** add View.ErrorBoundary ([689bf18](https://github.com/brnrdog/xote/commit/689bf18fe8567ce3ede2b4e33fc12c8dc81d7317))
* **view:** add View.Portal ([#174](https://github.com/brnrdog/xote/issues/174)) ([49979eb](https://github.com/brnrdog/xote/commit/49979eb3a4d7b395395a8985ff80c8591aaa50d6))


### Performance Improvements

* **jsx:** walk only the props an element was given ([d956450](https://github.com/brnrdog/xote/commit/d956450659b54d9b93f9a96a1db8898a6fafeee4))
* **render:** own state per region and clone repeated shapes ([9622940](https://github.com/brnrdog/xote/commit/9622940525fe26b778d189eeb2c0faa426d09662))
* **render:** update reactive text in place ([19ceee2](https://github.com/brnrdog/xote/commit/19ceee29320a4fcf0309ab90dc67e0e39323b6da))

# [7.2.0-beta.2](https://github.com/brnrdog/xote/compare/v7.2.0-beta.1...v7.2.0-beta.2) (2026-10-19)


### Bug Fixes

* **context:** keep effects and boundaries to their own subtree ([cf2cec7](https://github.com/brnrdog/xote/commit/cf2cec73f384ae51ef3505677572d2a919ba82b7))


### Features

* add Resource and View.Suspense ([#173](https://github.com/brnrdog/xote/issues/173)) ([32ce93e](https://github.com/brnrdog/xote/commit/32ce93e2eafbcbc3d33aab70d096b4a2242c0b33))
* **context:** add Context for values scoped to a subtree ([edd5192](https://github.com/brnrdog/xote/commit/edd5192d6ca89b5e76a62de60ba2cb94d77bc0b6))
* **view:** add element refs, onMount and onCleanup ([#170](https://github.com/brnrdog/xote/issues/170)) ([80e91d1](https://github.com/brnrdog/xote/commit/80e91d107480f4a1f152dd52ebe671199bc1a496))
* **view:** add View.ErrorBoundary ([689bf18](https://github.com/brnrdog/xote/commit/689bf18fe8567ce3ede2b4e33fc12c8dc81d7317))
* **view:** add View.Portal ([#174](https://github.com/brnrdog/xote/issues/174)) ([49979eb](https://github.com/brnrdog/xote/commit/49979eb3a4d7b395395a8985ff80c8591aaa50d6))


### Performance Improvements

* **jsx:** walk only the props an element was given ([d956450](https://github.com/brnrdog/xote/commit/d956450659b54d9b93f9a96a1db8898a6fafeee4))
* **render:** own state per region and clone repeated shapes ([9622940](https://github.com/brnrdog/xote/commit/9622940525fe26b778d189eeb2c0faa426d09662))
* **render:** update reactive text in place ([19ceee2](https://github.com/brnrdog/xote/commit/19ceee29320a4fcf0309ab90dc67e0e39323b6da))

# [7.2.0-beta.1](https://github.com/brnrdog/xote/compare/v7.1.0...v7.2.0-beta.1) (2026-09-19)


### Bug Fixes

* **ppx,view:** harden bare-child coercion, widen read detection, warn on ppx ABI mismatch ([27fc5d0](https://github.com/brnrdog/xote/commit/27fc5d03dd121eae5047af71878854efd86c39d5))
* **ppx:** close silent-reactivity gaps and fail fast on ABI mismatch ([91f57c4](https://github.com/brnrdog/xote/commit/91f57c4aee5b95001e49cccd110008304d9d6569))
* **ppx:** decompose control-flow branches when the condition is not reactive ([5628084](https://github.com/brnrdog/xote/commit/5628084eb36663c9606c584f5f80fd61a9bfcea7))
* **ppx:** decompose fragment bodies so nested reactive regions stay independent ([d27a1a4](https://github.com/brnrdog/xote/commit/d27a1a4a2954af51e2e6eaaca9fad804c077e3d1))
* **ppx:** decompose render callbacks so their bodies are treated as node position ([cd48499](https://github.com/brnrdog/xote/commit/cd4849907089696282eb31dc6a67263a2e89a692))
* **ppx:** don't double-thunk values already written as functions ([219f897](https://github.com/brnrdog/xote/commit/219f89725bcdb1baad1d34ce7917cc1c61cdd8e2))
* **ppx:** harden install path and CI for the prebuilt binaries ([e814d2c](https://github.com/brnrdog/xote/commit/e814d2cc2ab3a1986b918a17d9c5edd01fa1c9b5))
* **ppx:** harden install path and CI for the prebuilt binaries ([8ca3364](https://github.com/brnrdog/xote/commit/8ca3364e772e27de4e62f07f578f3a1edb4907ef))
* **ppx:** only thunk eager signal reads, not reads deferred in lambdas ([3149c2f](https://github.com/brnrdog/xote/commit/3149c2fc14de13f64609950603baf5250010a5be))
* **ppx:** reach JSX wherever it appears, including helper functions ([b7855de](https://github.com/brnrdog/xote/commit/b7855de109995cb534fbf184df01770459f1c9fc))
* **ppx:** recognize namespaced value components and decompose JSX in container props ([34b3458](https://github.com/brnrdog/xote/commit/34b34585c783ac7255eed97392b1572b9afeeadf))
* **ppx:** stop nested .gitignore from stripping prebuilt binaries out of the npm tarball ([86c7588](https://github.com/brnrdog/xote/commit/86c7588eb4f9683e0c4f109c52175a4784ff2529))
* **ppx:** track local reactive helpers so hidden reads stay fine-grained ([648233c](https://github.com/brnrdog/xote/commit/648233c580b399f92d1575b561123c83f7f93386))
* **view:** re-coerce non-scalar View.child thunks on every run ([6bccab0](https://github.com/brnrdog/xote/commit/6bccab0112c5ca4d6c9599dc62c917c925572ea9))


### Features

* **ppx:** add [@xote](https://github.com/xote).component component-level annotation ([1c10e77](https://github.com/brnrdog/xote/commit/1c10e77e94dfe85d856b43ef5b24b8d46148477b))
* **ppx:** add [@xote](https://github.com/xote).component for fine-grained components ([26ca857](https://github.com/brnrdog/xote/commit/26ca8578c19fd4512ab8184edfce37dc0c72f757))
* **ppx:** add `[@xote](https://github.com/xote).component` for fine-grained components ([cd6b4d1](https://github.com/brnrdog/xote/commit/cd6b4d16ce38abb243fd739df3a3f0a75982bdc7))
* **ppx:** alias-aware signal detection in tracked-block ppx ([54ef22c](https://github.com/brnrdog/xote/commit/54ef22c95b124e3cd59bef99c39e91264be400e7))
* **ppx:** fine-grain JSX wherever it appears, including helper functions ([4638c91](https://github.com/brnrdog/xote/commit/4638c91d3d70a23f08a6858a2085e00788df65fd))
* **ppx:** fine-grain JSX wherever it appears, including helper functions ([d631140](https://github.com/brnrdog/xote/commit/d631140d65a5bfe35a519f4240a722e5be3f4aa9))
* **ppx:** make the tracked ppx production-ready and opt-in ([bac136a](https://github.com/brnrdog/xote/commit/bac136a7da33fee8c55a4361ea91391d57e05f7f))
* **ppx:** prototype fine-grained tracked-block compilation ([d591b8e](https://github.com/brnrdog/xote/commit/d591b8ea733403a8fbc598a1fffbbaeeff0c9758))
* **ppx:** ship prebuilt binaries so [@xote](https://github.com/xote).component needs no toolchain ([0f3d1b4](https://github.com/brnrdog/xote/commit/0f3d1b46eb4a28009dfbb2216d59028a2d55b07f))
* **ppx:** ship prebuilt binaries so `[@xote](https://github.com/xote).component` needs no toolchain ([59672b2](https://github.com/brnrdog/xote/commit/59672b2f222238e2a7e560f6fbbcc7d3d4149a73))
* **ppx:** ship prebuilt per-platform binaries and make [@xote](https://github.com/xote).component the standard setup ([92dd208](https://github.com/brnrdog/xote/commit/92dd2086772e37f1aeabb73b43ad975d76058d31))
* **ppx:** track only the condition in tracked control flow ([f2639f3](https://github.com/brnrdog/xote/commit/f2639f3f585ce4afd3d8d5f39e593b32467858db))
* **view:** add tracked() auto-tracked reactive block ([6697c80](https://github.com/brnrdog/xote/commit/6697c809d4b18ca04b2aece14c4eccf768fd9a4a)), closes [brnrdog/rescript-signals#34](https://github.com/brnrdog/rescript-signals/issues/34)
* **view:** add tracked() for auto-tracked reactive blocks ([2427c6b](https://github.com/brnrdog/xote/commit/2427c6bbb15a205fed42869b0c8f45c61e5a37d8))
* **view:** add tracked() for auto-tracked reactive blocks ([ae5c4e9](https://github.com/brnrdog/xote/commit/ae5c4e97d67abc369bc5bd127fe40953ba2d043b))
* **view:** coerce bare JSX children so value primitives are optional ([8b67a43](https://github.com/brnrdog/xote/commit/8b67a4387cb175dcd5517d1ab2154b30a8a541b9))
* **view:** coerce bare JSX children so value primitives are optional ([0721b84](https://github.com/brnrdog/xote/commit/0721b84085768d26f2432090492caacef30f59b0))
* **view:** coerce bare JSX children so value primitives are optional ([1586ef6](https://github.com/brnrdog/xote/commit/1586ef64af02e6dfbdfef9fff1589394fecf7a28))


### Performance Improvements

* **jsx:** walk only the props an element was given ([ac141b1](https://github.com/brnrdog/xote/commit/ac141b1f3094048b259ffaf16b59929fbffbb09a))
* **render:** own state per region and clone repeated shapes ([f0798d4](https://github.com/brnrdog/xote/commit/f0798d45880d6572dcb9774c28a66a7ac79fd1a7))
* **render:** update reactive text in place ([076774d](https://github.com/brnrdog/xote/commit/076774daadc183ea248c9ac7ca64dc44167b9516))

# [7.1.0](https://github.com/brnrdog/xote/compare/v7.0.0...v7.1.0) (2026-08-23)


### Bug Fixes

* **effect:** keep a disposed effect dead when its queued run fires ([547e86c](https://github.com/brnrdog/xote/commit/547e86cf490a4221175745928e2447e018407d25))
* **effect:** own effects created while a component renders ([ef49150](https://github.com/brnrdog/xote/commit/ef4915008b0dee33dacbdbc252f874f08545f159))
* enforce the public API boundary with interface files ([b1d6ded](https://github.com/brnrdog/xote/commit/b1d6ded889d74f711dfabc2db9386a717954dfc2))
* **hydration:** a hydrated keyed list never subscribed to its signal ([7240c9d](https://github.com/brnrdog/xote/commit/7240c9dcbfae53dab189f1050beff72b58e7ebcc))
* **owner:** restore the active scope when a component body throws ([291d8e9](https://github.com/brnrdog/xote/commit/291d8e9d41ae21b62b7543b82cccf26c9dcbb9aa))
* **ppx:** leave attrs and event handlers exactly as written ([7946943](https://github.com/brnrdog/xote/commit/79469433f8bc1aa53b0fe1348a5edd294d9a7bfa))
* **ppx:** leave the data object exactly as written ([d9c88b2](https://github.com/brnrdog/xote/commit/d9c88b2bc6285f8b4fe0cc0189f82acaf939926d))
* remove @rescript/core dependency ([fa11c35](https://github.com/brnrdog/xote/commit/fa11c35ae69d3dfb41f4c90ec6095f1c9126c9e6))
* **render:** make a component body its own reactive scope ([3bab9b7](https://github.com/brnrdog/xote/commit/3bab9b71c09345f0296758fbd6c89b5c4676a2e4)), closes [#17](https://github.com/brnrdog/xote/issues/17)
* **render:** release the computeds the library builds for a node ([71ec379](https://github.com/brnrdog/xote/commit/71ec379aa447680accfd7edc45076f54e3bd64ff))
* **render:** retire a replaced keyed row where it lives ([0807262](https://github.com/brnrdog/xote/commit/0807262780bd0e546129452bead566f14c2c501b))
* **render:** retire non-keyed children replaced by a keyed list ([b56f802](https://github.com/brnrdog/xote/commit/b56f80299153acb6cb21b09d25c3e43d7c085265))
* **router:** release a route region's computed with its node ([f0cf2dc](https://github.com/brnrdog/xote/commit/f0cf2dc7a976ebf573ac8cb56e718536171bbb81))


### Features

* include instructions for agents in the package ([450e210](https://github.com/brnrdog/xote/commit/450e210f3a9df0b2fa649efb73bb7d123784c98d))
* introduce MaybeSignal, deprecate Prop  ([f5da1e3](https://github.com/brnrdog/xote/commit/f5da1e39496022d0b79f9d7064e134b38052ae60))
* **jsx:** add attrs escape hatch and removable attributes ([d405274](https://github.com/brnrdog/xote/commit/d4052741612e6771ad144dc04f529898bfef9558))
* **maybe-signal:** add fold and View.render, fix toSignal ([#161](https://github.com/brnrdog/xote/issues/161)) ([4222f4d](https://github.com/brnrdog/xote/commit/4222f4d3634c1598882efd78f550a976ebaafb42))
* **ppx:** add [@xote](https://github.com/xote).component for fine-grained components ([1515c2c](https://github.com/brnrdog/xote/commit/1515c2c499f438d4145b93dff7ea86d4d3ab82ca))
* **ppx:** ship prebuilt binaries so [@xote](https://github.com/xote).component needs no toolchain ([0a55a1f](https://github.com/brnrdog/xote/commit/0a55a1f4b536e387ed459861b838fc1e9637b987))
* **view:** add tracked() blocks and coerce bare JSX children ([c602626](https://github.com/brnrdog/xote/commit/c6026265ce1e06fcc5d0a98f4193ca7329410619))


### Performance Improvements

* **render:** allocate an owner only when something registers ([89a120b](https://github.com/brnrdog/xote/commit/89a120bbd49a34a63c9ce604592c776af5f57a77))
* **render:** move only the rows a reorder actually displaces ([0992cc4](https://github.com/brnrdog/xote/commit/0992cc4b2ccf3cfeb37609135d4d6a6b43f14cdd))
* **render:** walk the disposal tree without snapshotting each node ([046e51f](https://github.com/brnrdog/xote/commit/046e51f8fe16282e391e1d6dc4db0e687be6f1ab))

# [7.0.0](https://github.com/brnrdog/xote/compare/v6.4.0...v7.0.0) (2026-07-13)


* refactor!: remove deprecated modules and redundant API aliases ([6745b54](https://github.com/brnrdog/xote/commit/6745b54967f553014b753c35b03e8f3e3e7da82c))


### Bug Fixes

* **docs:** resolve accessibility issues ([c8f2b45](https://github.com/brnrdog/xote/commit/c8f2b4591476fc2e0a7caccf9d5dc9f6e6cfb9dc))
* **router:** scroll hash targets after navigation ([8652f27](https://github.com/brnrdog/xote/commit/8652f27e877cc3cecfc8cd7d506cf89f5bcb6654))
* **view:** handle empty value primitive props ([e9ccdb1](https://github.com/brnrdog/xote/commit/e9ccdb160ea322ce0bbdd67611864267762d1042))


### Features

* add focused package entries ([e2ee407](https://github.com/brnrdog/xote/commit/e2ee407ee6ff109f7b99a17380df14bf8244b8b4))
* add mdx support to xote jsx runtime ([e09d13f](https://github.com/brnrdog/xote/commit/e09d13fa236b7a9652924bc3373b368efb2e1ba8))
* **jsx:** add conditional rendering primitives ([ad7558f](https://github.com/brnrdog/xote/commit/ad7558f4bef4ebf65ef9572ccef6ba46dce96c50))
* **jsx:** add list rendering primitives ([d6958ec](https://github.com/brnrdog/xote/commit/d6958ec867c65acf3af6d4ef65ee45652b525b58))
* **view:** add JSX value primitives ([bc704c4](https://github.com/brnrdog/xote/commit/bc704c49c725b580647b458111196f4841a23c80))
* **view:** render primitive children ([04305a3](https://github.com/brnrdog/xote/commit/04305a39f16b9a4feff4fcd510bcf0e951c6c6f9))
* **view:** support keyed rendering in For ([46be19f](https://github.com/brnrdog/xote/commit/46be19fc7f1af89397708029d7892ffff4f59ad4))


### BREAKING CHANGES

* - Remove the deprecated `Node` module (use `View`)
- Remove the deprecated `ReactiveProp` module (use `Prop`)
- Remove `View.list` / `View.keyedList` aliases (use `View.each` /
  `View.eachWithKey`)
- Remove `SSRState.make` (use `SSRState.signal`) and `SSRState.syncSignal`
  (use `SSRState.sync`)

Also drops the `Node`/`ReactiveProp` entries from `rescript.json`
`sources.public` and the `./node` / `./reactive-prop` package exports,
migrates in-repo examples/tests to the canonical names, and refreshes the
README (favouring the Router/Route/Link component APIs in the Router
section), CLAUDE.md, AGENTS.md, and the technical overview.

# [6.4.0](https://github.com/brnrdog/xote/compare/v6.3.0...v6.4.0) (2026-05-20)


### Bug Fixes

* empty view keyed children ([5fbe71b](https://github.com/brnrdog/xote/commit/5fbe71bfa2dd15818c5f1c58c7bc76759adbcd0e))


### Features

* add SVG attribute props to JSX Elements ([63592e5](https://github.com/brnrdog/xote/commit/63592e5d58bc581515b0bb707033f8d3246e1665))

# [6.3.0](https://github.com/brnrdog/xote/compare/v6.2.0...v6.3.0) (2026-05-12)


### Features

* add missing pointer event props ([3a8f596](https://github.com/brnrdog/xote/commit/3a8f596c2a516b0258e007e7080f07ac1d06ba47))

# [6.2.0](https://github.com/brnrdog/xote/compare/v6.1.2...v6.2.0) (2026-04-26)


### Bug Fixes

* connect keyed JSX to reconciliation ([6839f90](https://github.com/brnrdog/xote/commit/6839f90c8ff0838ce65427715ba65af57a76cce3))


### Features

* add clearer api aliases ([1bc01da](https://github.com/brnrdog/xote/commit/1bc01da9f3a871b38fae7f243fa2b99a2ce37690))
* promote View and Prop as primary modules ([5a1566f](https://github.com/brnrdog/xote/commit/5a1566fd13d1bd4af09dbce0b8e40bdf2a4cc948))

## [6.1.2](https://github.com/brnrdog/xote/compare/v6.1.1...v6.1.2) (2026-04-25)


### Bug Fixes

* defer initial select value until options mount ([7dd1c7f](https://github.com/brnrdog/xote/commit/7dd1c7ff45100edd1f7f56e1db3acf517e7fed6e))

## [6.1.1](https://github.com/brnrdog/xote/compare/v6.1.0...v6.1.1) (2026-04-25)


### Bug Fixes

* defer initial select value until options mount ([7dd1c7f](https://github.com/brnrdog/xote/commit/7dd1c7ff45100edd1f7f56e1db3acf517e7fed6e))

## [6.1.1](https://github.com/brnrdog/xote/compare/v6.1.0...v6.1.1) (2026-04-21)


### Performance Improvements

* bump rescript-signals to ^3.1.0 ([f9d3ef9](https://github.com/brnrdog/xote/commit/f9d3ef9a37acdc917dba35016e351fb82079fc17))

# [6.1.0](https://github.com/brnrdog/xote/compare/v6.0.1...v6.1.0) (2026-04-10)


### Features

* add draggable, hidden, title, and other missing JSX props ([e6de2ba](https://github.com/brnrdog/xote/commit/e6de2bae6c586fa863a1b40bfe2132f52469e8ee))

## [6.0.1](https://github.com/brnrdog/xote/compare/v6.0.0...v6.0.1) (2026-04-09)


### Bug Fixes

* add exports field to package.json ([c57ed32](https://github.com/brnrdog/xote/commit/c57ed3271263fa759c743990a104a56833ecc343))

# [6.0.0](https://github.com/brnrdog/xote/compare/v5.0.0...v6.0.0) (2026-04-08)


* refactor!: drop Xote__ prefix and use ReScript namespacing ([08991c4](https://github.com/brnrdog/xote/commit/08991c4499951e53054b491940d1908bb8d744cb))
* refactor!: rename Component module to Node ([0bb235b](https://github.com/brnrdog/xote/commit/0bb235bfa2a0e81b23710304cf0c93e9286a8cbd))
* refactor!: rename JSX module to XoteJSX ([ee870d4](https://github.com/brnrdog/xote/commit/ee870d47abfa40e0c0eb5dbabd9aabeb82eedbb8))
* refactor!: split HTML element builders into Html module ([8ffd83f](https://github.com/brnrdog/xote/commit/8ffd83f97ece1ef71640c3ab8cb9067140ab6542))
* refactor!: unify reactive node helpers under `signal` prefix ([b1a3ca7](https://github.com/brnrdog/xote/commit/b1a3ca7837f3e7e599cfc745518c526f10080bca))


### BREAKING CHANGES

* `Xote.Component` is renamed to `Xote.Node`. Replace all
`Component.text`, `Component.signalText`, `Component.element`,
`Component.mount`, etc. with the equivalent `Node.*` calls.
* The JSX module is now `Xote.XoteJSX`. Consumers must
update `rescript.json`:

  "jsx": { "version": 4, "module": "XoteJSX" }
* Element builders moved from `Component` to `Html`.
Replace `Xote.Component.div(...)` with `Xote.Html.div(...)` (and the
same for `span`, `button`, `input`, `h1`-`h3`, `p`, `ul`, `li`, `a`).
* The JSX module path changes from `Xote__JSX` to
`Xote.JSX`. Consumers must update their `rescript.json`:

  "jsx": { "version": 4, "module": "JSX" },
  "compiler-flags": ["-open Xote"]
* `Xote.Component.textSignal`, `reactiveString`,
`reactiveInt`, and `reactiveFloat` are removed. Replace call sites with
`signalText`, `signalInt`, and `signalFloat` respectively.

# [5.0.0](https://github.com/brnrdog/xote/compare/v4.16.1...v5.0.0) (2026-04-04)


* feat!: update to rescript-signals 2.0.0 ([fb2c897](https://github.com/brnrdog/xote/commit/fb2c89785ea2323a05e33240f602bab66613a84e))


### BREAKING CHANGES

* Effect.run now returns unit instead of a disposer.
Use Effect.runWithDisposer when you need to manually dispose an effect.

## [4.16.1](https://github.com/brnrdog/xote/compare/v4.16.0...v4.16.1) (2026-03-13)


### Bug Fixes

* use createElementNS for SVG elements to fix logo rendering ([#61](https://github.com/brnrdog/xote/issues/61)) ([7ffefe1](https://github.com/brnrdog/xote/commit/7ffefe1953dfbc8524c4b83fc208e4d3767ba3df))

# [4.16.0](https://github.com/brnrdog/xote/compare/v4.15.3...v4.16.0) (2026-03-12)


### Features

* expose Router.initSSR for server-side route initialization ([f232d0b](https://github.com/brnrdog/xote/commit/f232d0b1dba81725f6d23e2beaecca9e2905eb11))

## [4.15.3](https://github.com/brnrdog/xote/compare/v4.15.2...v4.15.3) (2026-03-12)


### Bug Fixes

* defer JSX component evaluation to render time via LazyComponent ([e685fc1](https://github.com/brnrdog/xote/commit/e685fc149ad324f2846ef9ea62f6670d36519cde))

## [4.15.2](https://github.com/brnrdog/xote/compare/v4.15.1...v4.15.2) (2026-03-12)


### Bug Fixes

* ensure computed attributes are only updated within the effect context ([#49](https://github.com/brnrdog/xote/issues/49)) ([ccf9905](https://github.com/brnrdog/xote/commit/ccf9905b4ab38e63317ad068c1a276febf0644c2))

## [4.15.1](https://github.com/brnrdog/xote/compare/v4.15.0...v4.15.1) (2026-03-07)


### Bug Fixes

* remove @rescript/core dependency and code formatting ([774b81f](https://github.com/brnrdog/xote/commit/774b81f37e816b98bc676384b0dab03b1f094dcc))

# [4.15.0](https://github.com/brnrdog/xote/compare/v4.14.0...v4.15.0) (2026-03-04)


### Features

* add support to common mouse events ([3811d10](https://github.com/brnrdog/xote/commit/3811d107b8c2afa911d94b51242205f1cc5d973d))

# [4.14.0](https://github.com/brnrdog/xote/compare/v4.13.0...v4.14.0) (2026-03-01)


### Features

* add server-side rendering with hydration ([8a30af3](https://github.com/brnrdog/xote/commit/8a30af3421cbae9c33cfe19e6e8b42b7e2e0be6f))

# [4.13.0](https://github.com/brnrdog/xote/compare/v4.12.0...v4.13.0) (2026-02-28)


### Features

* **router:** add scroll restoration for navigation ([a5b8434](https://github.com/brnrdog/xote/commit/a5b84344369a3cb8be713c5a60d050b9908173bc))

# [4.12.0](https://github.com/brnrdog/xote/compare/v4.11.0...v4.12.0) (2026-02-28)


### Features

* **jsx:** add support to contextmenu event ([#36](https://github.com/brnrdog/xote/issues/36)) ([68c7ba2](https://github.com/brnrdog/xote/commit/68c7ba28f73384b6f7f6d059eaeea4d8e94f6491))

# [4.11.0](https://github.com/brnrdog/xote/compare/v4.10.1...v4.11.0) (2026-01-22)


### Features

* update rescript from 1.3.0 to 1.3.3 ([35c9a4e](https://github.com/brnrdog/xote/commit/35c9a4e2e9f9cc631edf0847389a47a5887420ec))

## [4.10.1](https://github.com/brnrdog/xote/compare/v4.10.0...v4.10.1) (2026-01-10)


### Bug Fixes

* ensures all router instances share same state ([a754f96](https://github.com/brnrdog/xote/commit/a754f96123f36add51e1a7c9893c4f5aa1462130))

# [4.10.0](https://github.com/brnrdog/xote/compare/v4.9.0...v4.10.0) (2026-01-10)


### Features

* **router:** add base path option to router initialization ([b54c6e9](https://github.com/brnrdog/xote/commit/b54c6e99acd62a180a4166183f9d5ddb3cd37093))

# [4.9.0](https://github.com/brnrdog/xote/compare/v4.8.0...v4.9.0) (2026-01-06)


### Features

* **component:** add helpers for rendering reactive and static values ([c4b7526](https://github.com/brnrdog/xote/commit/c4b7526d9c41945817453b523af133da8c105d7b))

# [4.8.0](https://github.com/brnrdog/xote/compare/v4.7.0...v4.8.0) (2025-12-31)


### Features

* **router:** add Link component ([0e8d215](https://github.com/brnrdog/xote/commit/0e8d2152f478d30025c3886ca6047836628b9868))

# [4.7.0](https://github.com/brnrdog/xote/compare/v4.6.0...v4.7.0) (2025-12-29)


### Features

* **jsx:** allow ReactiveProp.t besides raw values ([0e082f5](https://github.com/brnrdog/xote/commit/0e082f575199d97433d27a3aa58199ac3cd5cfee))
* **reactive-prop:** add helper functions for static and reactive ([2e82b1a](https://github.com/brnrdog/xote/commit/2e82b1a396b5e29ad11c7f76062f53130c1113aa))

# [4.6.0](https://github.com/brnrdog/xote/compare/v4.5.0...v4.6.0) (2025-12-29)


### Features

* expose ReactiveProp from Xote module ([3704a62](https://github.com/brnrdog/xote/commit/3704a6218cabe7a5e89b1c00bda17db989aa1a5c))

# [4.5.0](https://github.com/brnrdog/xote/compare/v4.4.3...v4.5.0) (2025-12-29)


### Features

* introduce ReactiveProp module ([0dde3b8](https://github.com/brnrdog/xote/commit/0dde3b81c3d2872455e20f110a2793e845179bcf))

## [4.4.3](https://github.com/brnrdog/xote/compare/v4.4.2...v4.4.3) (2025-12-20)


### Bug Fixes

* **component:** boolean attributes ([60e1155](https://github.com/brnrdog/xote/commit/60e11557f1d2b38560da593f153f4f5ea0267471))

## [4.4.2](https://github.com/brnrdog/xote/compare/v4.4.1...v4.4.2) (2025-12-20)


### Bug Fixes

* **jsx:** reactive support for boolean attributes ([c54ed60](https://github.com/brnrdog/xote/commit/c54ed60f174bd2049f27809f21f354546ba65912))

## [4.4.1](https://github.com/brnrdog/xote/compare/v4.4.0...v4.4.1) (2025-12-20)


### Bug Fixes

* **component:** attribute and property handling ([c49cbc0](https://github.com/brnrdog/xote/commit/c49cbc0d3b486c7a68b59a65671b139ae8b1eac5))

# [4.4.0](https://github.com/brnrdog/xote/compare/v4.3.1...v4.4.0) (2025-12-19)


### Features

* **jsx:** add support to many other common attributes ([d3460d8](https://github.com/brnrdog/xote/commit/d3460d84012964c5dc6a5659f42ada62465a8e18))
* **jsx:** add support to name attributes ([07de33d](https://github.com/brnrdog/xote/commit/07de33d9ac86c955efd1f04bc088217689288f08))

## [4.3.1](https://github.com/brnrdog/xote/compare/v4.3.0...v4.3.1) (2025-12-18)


### Bug Fixes

* expose missing source files for rescript projects ([4d93ebb](https://github.com/brnrdog/xote/commit/4d93ebbe77260381ca7058562626697c42da1aa1))

# [4.3.0](https://github.com/brnrdog/xote/compare/v4.2.0...v4.3.0) (2025-12-15)


### Features

* update rescript-signals from 1.2.0 to 1.3.0 ([f5f5c1b](https://github.com/brnrdog/xote/commit/f5f5c1bfd78dd2fedb89aa0bc6cfe26221b70f20))

# [4.2.0](https://github.com/brnrdog/xote/compare/v4.1.1...v4.2.0) (2025-12-14)


### Features

* **component:** introduce keyedList for list reconciliation ([#24](https://github.com/brnrdog/xote/issues/24)) ([96800de](https://github.com/brnrdog/xote/commit/96800dec3c9bbd32305643c0b36c74b993055650))

## [4.1.1](https://github.com/brnrdog/xote/compare/v4.1.0...v4.1.1) (2025-12-14)


### Bug Fixes

* **components:** fix component disposal ([adbfcce](https://github.com/brnrdog/xote/commit/adbfccefa088d87f0c00a38fd2b20792c911f4a0))

# [4.1.0](https://github.com/brnrdog/xote/compare/v4.0.0...v4.1.0) (2025-12-05)


### Features

* update rescript-signals from v1.0.1 to v1.2.0 ([d1f76d8](https://github.com/brnrdog/xote/commit/d1f76d809d70cb95f5757aa0f4483f6f6768876c))

# [4.0.0](https://github.com/brnrdog/xote/compare/v3.0.0...v4.0.0) (2025-12-02)


### Code Refactoring

* move signals to rescript-signals ([848b3b8](https://github.com/brnrdog/xote/commit/848b3b825e620c72cfb309ca7a170c7d16833043))


### BREAKING CHANGES

* - Xote.Core.t -> Xote.Signal.t
- Core.batch removed from API

# [3.0.0](https://github.com/brnrdog/xote/compare/v2.0.0...v3.0.0) (2025-11-28)


* fix!: add cleanup callback support to effects ([7aade4f](https://github.com/brnrdog/xote/commit/7aade4f3cb95a284169c42fa6771e31d33613b7c))
* refactor!: simplify Computed API with internal tracking ([5d9bc01](https://github.com/brnrdog/xote/commit/5d9bc0130208b8ebdde90f1207ae101695a6b6af))


### Bug Fixes

* add disposal support for computed observers ([f2e8a17](https://github.com/brnrdog/xote/commit/f2e8a177a37d87abc2477805a39e0eb896946664))
* add equality check to Signal.set to prevent unnecessary notifications ([2680a19](https://github.com/brnrdog/xote/commit/2680a195e8adfa9cf2ed3d3c5bb236044bf04027))
* convert recursive scheduler to iterative loop ([0b69c76](https://github.com/brnrdog/xote/commit/0b69c76d40130fb436b9df4feae8e4785deccc88))
* restore global tracking state on exceptions ([a6e5b70](https://github.com/brnrdog/xote/commit/a6e5b7030e59fb7e8323896ba1b02c44668a81f9))
* signal set structural equality check on objects with functions ([803aaba](https://github.com/brnrdog/xote/commit/803aaba12f75b7df660de1f11257b4eb1a3b4aa5))


### Features

* add automatic disposal for computed values ([d2f04db](https://github.com/brnrdog/xote/commit/d2f04dbe630388aa75a369c3785c4aa4ff2050b3))


### BREAKING CHANGES

* Computed.make now returns Core.t<'a> instead of
(Core.t<'a>, unit => unit). Use Computed.dispose(signal) for manual
disposal instead of calling the dispose function from the tuple.

Before:
  let (signal, dispose) = Computed.make(() => ...)
  dispose()

After:
  let signal = Computed.make(() => ...)
  Computed.dispose(signal)

This aligns better with common patterns in other reactive libraries
like Solid and Preact, providing a cleaner and more intuitive API.
* Effect.run now expects functions to return option<unit => unit> instead of unit. All existing effects must be updated to return None or Some(cleanupFn).

# [2.0.0](https://github.com/brnrdog/xote/compare/v1.3.3...v2.0.0) (2025-11-27)


* chore!: upgrade to ReScript v12.0.0 ([b20b9e0](https://github.com/brnrdog/xote/commit/b20b9e032cd62d6d2e1eea83adbe53ab412cea94)), closes [#function](https://github.com/brnrdog/xote/issues/function) [#object](https://github.com/brnrdog/xote/issues/object) [#function](https://github.com/brnrdog/xote/issues/function)


### BREAKING CHANGES

* ReScript v12 introduces API changes that affect the typeof operator and configuration fields. Projects upgrading will need to:
- Update rescript.json to use 'dependencies' and 'compiler-flags' instead of 'bs-dependencies' and 'bsc-flags'

## [1.3.3](https://github.com/brnrdog/xote/compare/v1.3.2...v1.3.3) (2025-11-26)


### Bug Fixes

* implement topological ordering to prevent scheduling glitches ([51f1a8c](https://github.com/brnrdog/xote/commit/51f1a8ca592c8e722e0a05d37017604e40547062))

## [1.3.2](https://github.com/brnrdog/xote/compare/v1.3.1...v1.3.2) (2025-11-24)


### Bug Fixes

* automatic disposal of reactive observers to prevent memory leaks ([befae81](https://github.com/brnrdog/xote/commit/befae8116f47347179f8d5bdfe6355b40942c79a)), closes [#7](https://github.com/brnrdog/xote/issues/7)
* preserve signal fragment effect when disposing children ([c3d530c](https://github.com/brnrdog/xote/commit/c3d530ccc344d58cc73aa209bbe02f0b87e7cd9a))

## [1.3.1](https://github.com/brnrdog/xote/compare/v1.3.0...v1.3.1) (2025-11-21)


### Bug Fixes

* preserve observer tracking context during nested execution ([afb9450](https://github.com/brnrdog/xote/commit/afb945059ca026072f777859e781fd086e88189b))

# [1.3.0](https://github.com/brnrdog/xote/compare/v1.2.1...v1.3.0) (2025-11-21)


### Features

* add support to data attributes in Xote.JSX ([903c265](https://github.com/brnrdog/xote/commit/903c265352d5344118dd8a66d65b2ec20ab57042))

## [1.2.1](https://github.com/brnrdog/xote/compare/v1.2.0...v1.2.1) (2025-11-19)


### Bug Fixes

* enable reactivity for JSX element attributes ([0ea7235](https://github.com/brnrdog/xote/commit/0ea72353a6a6d26b38e1f7c1058d95f843d3e898))

# [1.2.0](https://github.com/brnrdog/xote/compare/v1.1.0...v1.2.0) (2025-11-19)


### Features

* bump version to 1.2.0 ([19425d9](https://github.com/brnrdog/xote/commit/19425d976e540381ac85736b46b8a994c57f4fa8))

# [1.1.0](https://github.com/brnrdog/xote/compare/v1.0.1...v1.1.0) (2025-11-18)


### Bug Fixes

* revert keyed list reconciliation ([60aa2a0](https://github.com/brnrdog/xote/commit/60aa2a093fdae4d26558c4d4aec4e2e9f9384964))


### Features

* add JSX support with generic transform ([d71175d](https://github.com/brnrdog/xote/commit/d71175dc0a2680996b7725ba3c781cdd8c706b49))
* change className to class in JSX props ([2515242](https://github.com/brnrdog/xote/commit/251524249328cf06f78dfdfbcf348f1552e88e9f))
* implement keyed list reconciliation for efficient updates ([dd9c0b8](https://github.com/brnrdog/xote/commit/dd9c0b8c5d5473b1bdfc0aa8acc1dec8cec21999))
* standardize JSX component naming convention ([f683316](https://github.com/brnrdog/xote/commit/f68331613466a94004d34299b21b26c43bf43c0b))

## [1.0.1](https://github.com/brnrdog/xote/compare/v1.0.0...v1.0.1) (2025-11-02)


### Bug Fixes

* optimize build configuration and reduce bundle size ([f9e50dc](https://github.com/brnrdog/xote/commit/f9e50dc9ac713135de5cba589e49c4ff03fbaeb0))

# 1.0.0 (2025-11-02)


### Bug Fixes

* adjust build configuration and dist output ([5dcca3b](https://github.com/brnrdog/xote/commit/5dcca3beb89e25aa55c6fba7a4b67c59661d75bd))
* improve signal reactivity and add todo styling ([495f0bb](https://github.com/brnrdog/xote/commit/495f0bb52eaa8de89214f957f30b078f07029569))
* rescript build in release workflow ([9b2fb19](https://github.com/brnrdog/xote/commit/9b2fb1948b4f168de66da5fd96282ddcf82d8dca))
* version bump ([2794ae6](https://github.com/brnrdog/xote/commit/2794ae697f5c3448d946b9fc5c7d1c0defa8be1a))
* version bump for release ([72fb74f](https://github.com/brnrdog/xote/commit/72fb74f2cf3d4a2389daf5363457d5d7ad4eaed1))


### Features

* add Component system with automatic reactivity ([38815ed](https://github.com/brnrdog/xote/commit/38815ed3d1400c5511b790011d60081b317a69ac))
* add demo ([cf3faf3](https://github.com/brnrdog/xote/commit/cf3faf34c07d85a60d78d5f9539d2e2132f3b85a))
* bump version ([5ac8b19](https://github.com/brnrdog/xote/commit/5ac8b19a954d3fa10ce0f0d866f86fb74e3ad456))
* **component:** set reactivity to component element attributes ([57217e3](https://github.com/brnrdog/xote/commit/57217e3951303033f4e29801bb24c85bc3313ad1))
* **component:** simplify signalText to accept function directly ([9a9d551](https://github.com/brnrdog/xote/commit/9a9d551b0f080ed2321597f9aeb85b41153890d3))
* **component:** unify attrs and signalAttrs into single attrs parameter ([d8942d9](https://github.com/brnrdog/xote/commit/d8942d9b4522a2f232d37970b8f55a8883999ecc))
* minimal signal implementation based on the TC39 proposal ([9b78d0b](https://github.com/brnrdog/xote/commit/9b78d0b62ba21c953d909459036246f334b6613e))
* **router:** add signal-based routing with pattern matching ([7bab79e](https://github.com/brnrdog/xote/commit/7bab79eb46fc35c9f90d09391bb71209485aa1d5))

# [1.1.0](https://github.com/brnrdog/xote/compare/v1.0.3...v1.1.0) (2025-11-02)


### Features

* **component:** set reactivity to component element attributes ([57217e3](https://github.com/brnrdog/xote/commit/57217e3951303033f4e29801bb24c85bc3313ad1))
* **component:** simplify signalText to accept function directly ([9a9d551](https://github.com/brnrdog/xote/commit/9a9d551b0f080ed2321597f9aeb85b41153890d3))
* **component:** unify attrs and signalAttrs into single attrs parameter ([d8942d9](https://github.com/brnrdog/xote/commit/d8942d9b4522a2f232d37970b8f55a8883999ecc))
* **router:** add signal-based routing with pattern matching ([7bab79e](https://github.com/brnrdog/xote/commit/7bab79eb46fc35c9f90d09391bb71209485aa1d5))

# [1.1.0](https://github.com/brnrdog/xote/compare/v1.0.3...v1.1.0) (2025-11-01)


### Features

* **component:** set reactivity to component element attributes ([57217e3](https://github.com/brnrdog/xote/commit/57217e3951303033f4e29801bb24c85bc3313ad1))
* **component:** simplify signalText to accept function directly ([9a9d551](https://github.com/brnrdog/xote/commit/9a9d551b0f080ed2321597f9aeb85b41153890d3))
* **component:** unify attrs and signalAttrs into single attrs parameter ([d8942d9](https://github.com/brnrdog/xote/commit/d8942d9b4522a2f232d37970b8f55a8883999ecc))

# [1.1.0](https://github.com/brnrdog/xote/compare/v1.0.3...v1.1.0) (2025-10-31)


### Features

* **component:** add support to a tags ([8ea09c1](https://github.com/brnrdog/xote/commit/8ea09c19aaed9383b80d6cd15e61ae75113c6d73))

## [1.0.3](https://github.com/brnrdog/xote/compare/v1.0.2...v1.0.3) (2025-10-31)


### Bug Fixes

* adjust build configuration and dist output ([5dcca3b](https://github.com/brnrdog/xote/commit/5dcca3beb89e25aa55c6fba7a4b67c59661d75bd))
* rescript build in release workflow ([9b2fb19](https://github.com/brnrdog/xote/commit/9b2fb1948b4f168de66da5fd96282ddcf82d8dca))

## [1.0.2](https://github.com/brnrdog/xote/compare/v1.0.1...v1.0.2) (2025-10-30)


### Bug Fixes

* version bump ([2794ae6](https://github.com/brnrdog/xote/commit/2794ae697f5c3448d946b9fc5c7d1c0defa8be1a))

## [1.0.1](https://github.com/brnrdog/xote/compare/v1.0.0...v1.0.1) (2025-10-30)


### Bug Fixes

* version bump for release ([72fb74f](https://github.com/brnrdog/xote/commit/72fb74f2cf3d4a2389daf5363457d5d7ad4eaed1))

# 1.0.0 (2025-10-30)


### Bug Fixes

* improve signal reactivity and add todo styling ([495f0bb](https://github.com/brnrdog/xote/commit/495f0bb52eaa8de89214f957f30b078f07029569))


### Features

* add Component system with automatic reactivity ([38815ed](https://github.com/brnrdog/xote/commit/38815ed3d1400c5511b790011d60081b317a69ac))
* add demo ([cf3faf3](https://github.com/brnrdog/xote/commit/cf3faf34c07d85a60d78d5f9539d2e2132f3b85a))
* minimal signal implementation based on the TC39 proposal ([9b78d0b](https://github.com/brnrdog/xote/commit/9b78d0b62ba21c953d909459036246f334b6613e))
