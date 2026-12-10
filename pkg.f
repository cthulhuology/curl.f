\ pkg.f
\ -----
\ A tiny package-manager layer over SwiftForth's include system.
\
\ Instead of hardcoding absolute or ../relative paths across sibling
\ repos, a dependency is named by its github coordinates:
\
\     need cthulhuology/raylib.f/linux/raylib.f
\          `-------- user/repo --------'`- in-repo path -'
\
\ `need` resolves the reference against, in order:
\
\     1. ~/forth/<repo>/<path>           local working checkout (dev)
\     2. ~/.forth-pkg/<user>/<repo>/...  the download cache
\     3. raw.githubusercontent.com       fetched (via libcurl) into (2)
\
\ Resolution is lazy and per-file: because every cross-file reference is
\ written with `need`, walking the include graph downloads exactly the
\ files it touches, one at a time -- no per-repo manifest required.
\
\ Local checkouts always win, so day-to-day edits use your working trees
\ in ~/forth; a bare machine fetches into the cache.  Either way the
\ source is identical -- no symlinks, no ../, no absolute paths.
\
\ `need` is REQUIRE-style: a file already included is not loaded again.
\
\ The package root is ~/forth: a dependency <user>/<repo> is looked for
\ at ~/forth/<repo> first.  pkg.f itself lives in ~/forth/curl.f, so it
\ loads its sibling curl.f by that absolute path -- a plain `include
\ curl.f` would resolve against the *caller's* cwd and break when a
\ build is driven from another repo's directory.

[defined] curl_easy_init 0= [if]
   $HOME zcount pad zplace  s" /forth/curl.f/curl.f" pad zappend
   pad zcount required
[then]

\ --------------------------------------------------------------------
\ libcurl URL -> file
\ --------------------------------------------------------------------

: (pkg-write) ( ptr size nmemb fd -- n )     \ libcurl write callback
   _param_3 _param_0 _param_1 _param_2 * write ;
' (pkg-write) 0 CALLBACK: pkg-write-cb

0 value pkg-cl
0 value pkg-fd

CURL_GLOBAL_ALL curl_global_init drop

: pkg-fetch ( zurl zpath -- )                \ download zurl into file zpath
   zcount w/o create-file throw to pkg-fd     ( zurl )
   curl_easy_init to pkg-cl
   pkg-cl CURLOPT_URL          rot             curl_easy_setopt drop
   pkg-cl CURLOPT_NOPROGRESS     1             curl_easy_setopt drop
   pkg-cl CURLOPT_FOLLOWLOCATION 1             curl_easy_setopt drop
   pkg-cl CURLOPT_WRITEFUNCTION  pkg-write-cb  curl_easy_setopt drop
   pkg-cl CURLOPT_WRITEDATA      pkg-fd        curl_easy_setopt drop
   pkg-cl curl_easy_perform drop
   pkg-cl curl_easy_cleanup
   pkg-fd close-file throw ;

\ --------------------------------------------------------------------
\ Reference parsing: "user/repo/in/repo/path" -> three z-strings
\ --------------------------------------------------------------------

create pkg-user  256 allot
create pkg-repo  256 allot
create pkg-path  512 allot

: >z ( a u zbuf -- )   zplace ;

: /split ( a u -- head-a head-u tail-a tail-u )
   2dup [char] / scan {: sa su :}            \ sa su = string from the '/'
   su -                                      \ head = a .. first '/'
   su 0= if  0 0  else  sa 1+ su 1-  then ;  \ tail = after the '/'

: pkg-parse ( a u -- )
   /split  2>r  pkg-user >z  2r>             \ user
   /split  2>r  pkg-repo >z  2r>             \ repo
   pkg-path >z ;                             \ remaining in-repo path

\ --------------------------------------------------------------------
\ Candidate path / URL builders
\ --------------------------------------------------------------------

create pkg-buf  1024 allot                   \ path we hand to REQUIRED
create pkg-url  1024 allot                   \ raw.githubusercontent.com URL
create pkg-dir  1024 allot                   \ directory to mkdir -p
create pkg-sys  1024 allot                   \ "mkdir -p ..." command

: build-local ( -- )                         \ ~/forth/<repo>/<path>
   $HOME zcount pkg-buf zplace
   s" /forth/"    pkg-buf zappend
   pkg-repo zcount pkg-buf zappend
   s" /"          pkg-buf zappend
   pkg-path zcount pkg-buf zappend ;

: build-cache ( -- )                         \ ~/.forth-pkg/<user>/<repo>/<path>
   $HOME zcount pkg-buf zplace
   s" /.forth-pkg/" pkg-buf zappend
   pkg-user zcount pkg-buf zappend  s" /" pkg-buf zappend
   pkg-repo zcount pkg-buf zappend  s" /" pkg-buf zappend
   pkg-path zcount pkg-buf zappend ;

: build-url ( -- )
   s" https://raw.githubusercontent.com/" pkg-url zplace
   pkg-user zcount pkg-url zappend  s" /" pkg-url zappend
   pkg-repo zcount pkg-url zappend  s" /master/" pkg-url zappend
   pkg-path zcount pkg-url zappend ;

: zchop/ ( zaddr -- )                        \ truncate z-string at last '/'
   zcount
   begin dup 0> while
      1-  2dup + c@ [char] / = if
         2dup + 0 swap c!  2drop exit
      then
   repeat 2drop ;

: make-parent ( -- )                         \ mkdir -p the dir holding pkg-buf
   pkg-buf zcount pkg-dir zplace  pkg-dir zchop/
   s" mkdir -p " pkg-sys zplace  pkg-dir zcount pkg-sys zappend
   pkg-sys system drop ;          \ libc system() takes a z-string addr

\ --------------------------------------------------------------------
\ need
\ --------------------------------------------------------------------

: pkg-load ( -- )   pkg-buf zcount required ;

: need ( "user/repo/path" -- )
   bl word count pkg-parse
   build-local  pkg-buf is-file if  pkg-load exit  then
   build-cache  pkg-buf is-file if  pkg-load exit  then
   build-url                               \ cache miss: fetch
   cr ." fetching " pkg-url zcount type cr
   make-parent
   pkg-url pkg-buf pkg-fetch
   pkg-load ;
