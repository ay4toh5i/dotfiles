# Temporary workaround for WezTerm's bundled Cairo on Clang 23.
# Remove this overlay and its import once the pinned source includes the fix.
final: prev: {
  wezterm = prev.wezterm.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      # Cairo's fallback CAS takes void **; Clang 23 rejects typed pointer locations.
      substituteInPlace deps/cairo/cairo/src/cairo-atomic-private.h \
        --replace-fail '_cairo_atomic_ptr_cmpxchg_return_old_impl (x, oldv, newv)' \
          '_cairo_atomic_ptr_cmpxchg_return_old_impl ((void **) (x), oldv, newv)'
    '';
  });
}
