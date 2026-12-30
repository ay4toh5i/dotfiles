# Temporary workaround for libftdi 1.6rc1.
# Remove this overlay and its import once nixpkgs fixes Python3 linking.
final: prev: {
  libftdi1 = prev.libftdi1.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      # libftdi 1.6rc1 finds Python3 but links the obsolete PYTHON_LIBRARIES variable.
      substituteInPlace python/CMakeLists.txt \
        --replace-fail 'swig_link_libraries(pyftdi1 ''${PYTHON_LIBRARIES})' \
          'swig_link_libraries(pyftdi1 Python3::Python)'
    '';
  });
}
