# GEPA criteria optimization for Granite Guardian 4.1 (JupyterLab + vLLM).
# torch 2.14 (pulled in by vLLM 0.35) is built for CUDA 13: the host needs NVIDIA driver >= 580
# and the NVIDIA Container Toolkit. CUDA libraries come from the Python wheels, so a "base" image is enough.
FROM nvidia/cuda:13.0.2-base-ubuntu24.04

COPY --from=ghcr.io/astral-sh/uv:0.11.2 /uv /uvx /bin/

# build-essential: Triton / FlashInfer compile small kernels at runtime and need a C compiler.
RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential ca-certificates git tini \
 && rm -rf /var/lib/apt/lists/*

ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_INSTALL_DIR=/opt/python \
    UV_PROJECT_ENVIRONMENT=/opt/venv \
    PATH=/opt/venv/bin:$PATH \
    HF_HOME=/cache/huggingface \
    VLLM_CACHE_ROOT=/cache/vllm \
    PYTHONUNBUFFERED=1

WORKDIR /workspace

# Dependencies first (cached layer), then the project files.
RUN --mount=type=cache,target=/root/.cache/uv \
    --mount=type=bind,source=uv.lock,target=uv.lock \
    --mount=type=bind,source=pyproject.toml,target=pyproject.toml \
    --mount=type=bind,source=.python-version,target=.python-version \
    uv sync --locked --no-dev --no-install-project

COPY pyproject.toml uv.lock .python-version README.md ./
COPY notebooks/ ./notebooks/
COPY data/ ./data/

RUN mkdir -p /cache/huggingface /cache/vllm /workspace/outputs

EXPOSE 8888
ENTRYPOINT ["/usr/bin/tini", "--"]
# Token comes from JUPYTER_TOKEN (set it in .env); Jupyter generates one if it is unset.
CMD ["jupyter", "lab", "--ip=0.0.0.0", "--port=8888", "--no-browser", "--allow-root", \
     "--ServerApp.root_dir=/workspace"]
