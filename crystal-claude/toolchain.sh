# Sourced by run.sh and test.sh, which set `dir`. Sets `link_flags`.
#
# Crystal programs link against PCRE2. Some systems ship only the runtime
# library (libpcre2-8.so.0) without the development symlink the linker wants;
# in that case make the symlink locally instead of requiring a system package.
link_flags=""
if [[ "$(cc -print-file-name=libpcre2-8.so)" == "libpcre2-8.so" ]]; then
  runtime="$(cc -print-file-name=libpcre2-8.so.0)"
  if [[ "$runtime" != "libpcre2-8.so.0" ]]; then
    mkdir -p "$dir/bin/lib"
    ln -sf "$runtime" "$dir/bin/lib/libpcre2-8.so"
    link_flags="-L$(printf '%q' "$dir/bin/lib")"
  fi
fi
