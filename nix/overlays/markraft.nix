final: _prev: {
  markraft = final.stdenvNoCC.mkDerivation rec {
    pname = "markraft";
    version = "0.2.3";

    src = final.fetchurl {
      url = "https://github.com/ahonn/markraft/releases/download/v${version}/Markraft-${version}-universal.zip";
      hash = "sha256-vlY1066S1KzZo5yy2LxrdxLdnOmB3eH44lgqzOwowpE=";
    };

    nativeBuildInputs = [ final.unzip ];
    sourceRoot = ".";
    dontBuild = true;
    # Preserve the upstream code signature on the notarized application bundle.
    dontFixup = true;

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/Applications"
      cp -R Markraft.app "$out/Applications/"
      runHook postInstall
    '';

    meta = with final.lib; {
      description = "Floating Markdown notepad for macOS";
      homepage = "https://github.com/ahonn/markraft";
      license = licenses.mit;
      sourceProvenance = [ sourceTypes.binaryNativeCode ];
      platforms = platforms.darwin;
    };
  };
}
