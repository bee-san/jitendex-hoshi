# jitendex-hoshi

> **Superseded by [bee-san/hoshi-dictionaries](https://github.com/bee-san/hoshi-dictionaries).**
>
> That repository publishes Jitendex alongside JMdict, JMnedict, KANJIDIC2 and Wiktionary,
> from one monthly workflow. New Jitendex builds land there:
> [`jitendex.hoshi.zst`](https://github.com/bee-san/hoshi-dictionaries/releases/latest/download/jitendex.hoshi.zst).
>
> This repository is archived. Its existing release stays up and its download URLs keep
> working, so nothing pinned to them breaks. One difference worth knowing: this repository
> published both `jitendex.hoshi` and `jitendex.hoshi.zst`, while hoshi-dictionaries publishes
> the compressed form only.

[Jitendex](https://jitendex.org) packaged as a single-file
[`.hoshi`](https://github.com/Manhhao/hoshidicts/blob/main/docs/hoshi-container-v1.md)
container, rebuilt monthly from the upstream release.

A `.hoshi` file is the directory a hoshidicts import produces, concatenated behind a header
and a section table. Loading one is a single `mmap` and an 8.8 KB `index.json` parse, so
there is no import step on the user's device: no JSON parsing, no zstd training, no index
building, no peak-RAM spike, no half-finished import to recover from, and identical bytes on
every device. On Jitendex 2026.08.11.0 that replaces a measured 574 ms import with a 0.05 ms
open.

Lookup speed is unchanged by design — same blobs, same hash table, same bloom filter, same
code path.

## Releases

Asset names carry no version, so these URLs are stable:

| Asset | |
| --- | --- |
| [`jitendex.hoshi`](../../releases/latest/download/jitendex.hoshi) | ready to `mmap`, no extraction |
| [`jitendex.hoshi.zst`](../../releases/latest/download/jitendex.hoshi.zst) | transport form, one streaming `zstd -d` |
| [`manifest.json`](../../releases/latest/download/manifest.json) | what was built, and from what |
| [`SHA256SUMS`](../../releases/latest/download/SHA256SUMS) | over the two containers |

```sh
curl -LO https://github.com/bee-san/jitendex-hoshi/releases/latest/download/jitendex.hoshi.zst
zstd -d jitendex.hoshi.zst
hoshidicts-cli verify jitendex.hoshi
hoshidicts-cli query jitendex.hoshi 食べる
```

Any hoshidicts consumer takes the container where it takes a directory:

```cpp
DictionaryQuery query;
query.add_term_dict("jitendex.hoshi");
```

`manifest.json` lets a client poll for a new build and choose a loader without downloading
the container:

```json
{
  "upstream_tag": "2026.08.11.0",
  "hoshidicts_tag": "...",
  "payload_version": 4,
  "kind": "term",
  "terms": 435448,
  "media": 250,
  "size": 99441236,
  "sha256": "...",
  "zst_size": 54428109,
  "zst_sha256": "..."
}
```

**`payload_version` is the field to gate on.** A payload v4 container carries a trained zstd
dictionary and needs an engine that knows about it; v3 does not.

The download is not a win: `jitendex.hoshi.zst` is 54 MB against a 38.7 MB Yomitan zip, and
decompressing it writes 95 MB. What you save is the import, not bytes over the wire.

## How it is built

`.github/workflows/build.yml` runs on the 15th of each month. Upstream lands between the 5th
and the 11th, so a cron on the 1st would usually sit on a month-old build. The job is
idempotent: it resolves the latest upstream tag and does nothing if `jitendex-<tag>` is
already published. `workflow_dispatch` triggers it by hand, with `force` to rebuild anyway.

Everything the workflow does lives in `scripts/build.sh`, so a broken run is reproducible
locally:

```sh
git submodule update --init --recursive
cmake -S hoshidicts -B build -DCMAKE_BUILD_TYPE=Release -DHOSHIDICTS_CLI=ON
cmake --build build --target hoshidicts-cli --parallel
scripts/build.sh 2026.08.11.0
```

GCC 14 or newer is required — the engine is C++23 and uses `std::views::as_rvalue` and
`std::ranges::to`.

The script fails loudly if the packed container's payload version is not
`EXPECTED_PAYLOAD_VERSION`, so a format change upstream becomes a deliberate, reviewed commit
here rather than a surprise in a published artifact.

A release's bytes are explained by two coordinates, both recorded in the notes and in
`manifest.json`: the upstream Jitendex tag and the hoshidicts commit the submodule is pinned
to. Note that byte-identical rebuilds are *not* achievable — the importer writes an
`importDate` into `index.json` — which is why checksums of what was actually built are
published instead of a reproducibility claim.

> The submodule is currently pinned to the branch that adds container support
> ([Manhhao/hoshidicts#31](https://github.com/Manhhao/hoshidicts/pull/31),
> [#32](https://github.com/Manhhao/hoshidicts/pull/32)). It moves to an upstream tag once
> those land.

## License

Dictionary data is **CC BY-SA 4.0** and the artifacts inherit it. The workflow and scripts
here are **GPL-3.0-or-later**, matching hoshidicts. See [NOTICE.md](NOTICE.md) for
attribution, which redistribution requires.
