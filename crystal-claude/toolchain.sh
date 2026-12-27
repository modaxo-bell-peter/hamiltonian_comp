# Sourced by run.sh and test.sh. Expects $dir to be the project directory.
#
# Crystal links against PCRE2. Where only its runtime library is installed (no
# libpcre2-dev), give the linker the unversioned name it looks for, inside bin/.
if ! echo 'int main(void){return 0;}' | cc -x c - -lpcre2-8 -o /dev/null 2>/dev/null; then
  runtime="$(PATH="$PATH:/sbin:/usr/sbin" ldconfig -p | awk '$1 == "libpcre2-8.so.0" && !found++ { print $NF }')"
  if [[ -n $runtime ]]; then
    mkdir -p "$dir/bin/lib"
    ln -sf "$runtime" "$dir/bin/lib/libpcre2-8.so"
    CRYSTAL_LIBRARY_PATH="$dir/bin/lib:$(crystal env CRYSTAL_LIBRARY_PATH)"
    export CRYSTAL_LIBRARY_PATH
  fi
fi
