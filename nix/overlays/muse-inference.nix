final: prev:
let
  python = prev.python3Packages;
  # Muse requires Transformers 5.18.x; keep the pin local to this application.
  transformers = python.transformers.overridePythonAttrs (old: {
    version = "5.18.0";
    pyproject = null;
    format = "wheel";
    src = prev.fetchurl {
      url = "https://files.pythonhosted.org/packages/2d/3b/f84d7d12886147c5267216ed6c57d1163e68d24a89b2ad29d835a7089463/transformers-5.18.0-py3-none-any.whl";
      hash = "sha256-155aUVpXLuPesz6w1Xi+R9kecMddVM8hv27t5u3vFKk=";
    };
    build-system = [ ];
    meta = old.meta // {
      changelog = "https://github.com/huggingface/transformers/releases/tag/v5.18.0";
    };
  });
in
{
  muse-inference = python.buildPythonApplication {
    pname = "muse-inference";
    version = "0.1.0rc7";
    format = "wheel";

    src = prev.fetchurl {
      url = "https://files.pythonhosted.org/packages/55/7b/f59b7ad2859e022845149d600e2ab2131e65e8292e9ef20e37c68a86b27a/muse_inference-0.1.0rc7-py3-none-macosx_26_0_arm64.whl";
      hash = "sha256-vxah6bt536iQzT5qNzLHl0+ZrWD0vS7kTkxXqHEnHsU=";
    };

    dependencies = with python; [
      fastapi
      uvicorn
      pydantic
      transformers
      jinja2
      jsonschema
      regex
      huggingface-hub
      httpx
      platformdirs
      pyyaml
    ];

    # Preserve the signature of the bundled Metal worker.
    dontStrip = true;

    pythonImportsCheck = [
      "muse_inference.cli"
      "muse_inference.runtime"
    ];

    meta = {
      description = "Local inference engine for Meta Muse models (macOS 26.2+)";
      homepage = "https://github.com/meta-models/muse-inference";
      license = prev.lib.licenses.asl20;
      platforms = [ "aarch64-darwin" ];
      mainProgram = "muse-inference";
    };
  };
}
