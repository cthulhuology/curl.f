SwiftForth bindings for libcurl — and a tiny package manager
============================================================

This repo is two things:

1. **`curl.f`** — SwiftForth FFI bindings for [libcurl](https://curl.se/libcurl/)
   (the easy interface plus the full `CURLOPT_*` option set).
2. **`pkg.f`** — a small package-manager layer (`need`) built on top of curl.f
   and SwiftForth's include system, so projects can share code across repos
   without hard-coded paths.

libcurl bindings
----------------

```forth
include curl.f

0 value h
: get ( zurl -- )
   curl_easy_init to h
   h CURLOPT_URL rot curl_easy_setopt drop
   h curl_easy_perform drop
   h curl_easy_cleanup ;
```

`LIBRARY libcurl.so` must be resolvable (e.g. `/usr/lib*/libcurl.so`). See
`url2file.f` / `download` for a complete URL→file example, and `simple.f` for a
minimal fetch.

The `need` package manager (`pkg.f`)
-------------------------------------

SwiftForth's native `include` is **cwd-relative**, has no search path, and does
not expand `~`, which makes it painful to share source across sibling repos —
every cross-repo include ends up as a hand-edited absolute or `../` path.
`pkg.f` fixes that. A dependency is named by its github coordinates:

```forth
need cthulhuology/raylib.f/linux/raylib.f
     \________________/ \_____________/
       user / repo        in-repo path
```

`need` resolves the reference against, in order:

1. `~/forth/<repo>/<path>` — your **local working checkout** (so day-to-day
   edits always win);
2. `~/.forth-pkg/<user>/<repo>/<path>` — the download **cache**;
3. `https://raw.githubusercontent.com/<user>/<repo>/master/<path>` — **fetched**
   (via libcurl) into the cache, then loaded.

Resolution is lazy and per-file: because every cross-file reference is written
with `need`, walking the include graph downloads exactly the files it touches —
no per-repo manifest needed. `need` is `REQUIRE`-style, so a file already loaded
is not loaded again. A bare machine only needs `curl.f` + `pkg.f` checked out to
bootstrap; everything else is fetched on demand.

### Using it

A buildable entry point bootstraps `need` once (library files that are only ever
`need`ed by an entry point inherit it and skip this):

```forth
[defined] need 0= [if]
   $HOME zcount pad zplace  s" /forth/curl.f/pkg.f" pad zappend  pad zcount included
[then]

need cthulhuology/ffi.f/ffi.f
need cthulhuology/raylib.f/linux/raylib.f
```

### Conventions / assumptions

- The package root is `~/forth` and repos are named exactly as on github
  (`raylib.f`, `curl.f`, `ffi.f`, …). `pkg.f` lives at `~/forth/curl.f/pkg.f`.
- References are always written in explicit `user/repo/...` form.
- The cache lives in `~/.forth-pkg/` (not `~/.forth`, which SwiftForth uses for
  its command history).
- Fetching tracks the `master` branch.

License
-------

MIT — see [LICENSE](LICENSE).

Dave Goehrig
