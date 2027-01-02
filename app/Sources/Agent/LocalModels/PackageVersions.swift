// 版本单（docs/adr/0012，本地模型统一管理第 01 张）：所有本地模型装进环境的 Python 库，连同它们自己要的那些，每样一个版本。
// 各模型只说要哪几样（SemanticSources、SpeechSources 的 packages，下面标着「直接要的」）；装的时候整张交给 uv 当约束（RuntimeSources.constraints），
// 带进来的那些也只能是这里写的版本：两个模型用同一个库时是同一个版本，换哪天装都一样，不跟着网上新出的走。
// 怎么来的：2026-11-25 在检查版里照直接要的那几样从国内镜像真装两个模型，把两个环境里装上的全列出来合成一张。只有 huggingface-hub
// 两边不一样（语义搜索 1.33.0、语音识别 2.4.0）：sentence-transformers 要它低于 2.0，语音识别要的那几样 1.31 以上都行，定成 1.33.0。
// 改这里就是动所有本地模型：改完每个模型都要在检查版里真跑一回（下载、试一回、真用一回）才能合。
enum PackageVersions {
    static let live: [String: String] = [
        // 两个模型都要的（35 样）
        "annotated-doc": "0.0.7",
        "annotated-types": "0.8.0",
        "anyio": "4.16.0",
        "certifi": "2026.11.20",
        "charset-normalizer": "3.5.3",
        "click": "8.5.1",
        "filelock": "4.3.1",
        "fsspec": "2026.9.0",
        "h11": "0.16.0",
        "hf-xet": "1.8.0",
        "huggingface-hub": "1.33.0",
        "idna": "3.20",
        "jinja2": "3.1.6",
        "markdown-it-py": "4.3.0",
        "markupsafe": "3.0.4",
        "mdurl": "0.1.2",
        "numpy": "2.5.5",  // 直接要的
        "packaging": "26.4",
        "pydantic": "2.14.4",
        "pydantic-core": "2.50.5",
        "pygments": "2.21.0",
        "pyyaml": "6.0.4",  // 直接要的
        "regex": "2026.11.25",
        "requests": "2.34.2",
        "rich": "15.0.0",
        "safetensors": "0.8.0",
        "scipy": "1.18.1",
        "shellingham": "1.5.4",
        "tokenizers": "0.23.3",
        "tqdm": "4.70.1",
        "transformers": "5.24.1",  // 直接要的
        "typer": "0.29.2",
        "typing-extensions": "4.16.0",
        "typing-inspection": "0.4.5",
        "urllib3": "2.8.0",
        // 只有语义搜索要的（17 样）
        "av": "19.0.2",
        "cloudpickle": "3.1.3",
        "httpcore": "1.0.9",
        "httpx": "0.28.1",
        "joblib": "1.6.0",
        "mpmath": "1.3.0",
        "narwhals": "2.29.0",
        "networkx": "3.7",
        "pillow": "13.0.0",  // 直接要的
        "qwen-vl-utils": "0.0.14",  // 直接要的
        "scikit-learn": "1.9.1",
        "sentence-transformers": "6.1.0",  // 直接要的
        "setuptools": "84.2.1",
        "sympy": "1.14.0",
        "threadpoolctl": "3.8.0",
        "torch": "2.14.1",  // 直接要的
        "torchvision": "0.29.1",  // 直接要的
        // 只有本地语音识别要的（11 样）
        "cffi": "2.1.1",
        "httpcore2": "2.16.2",
        "httpx2": "2.16.2",
        "miniaudio": "1.73",
        "mlx": "0.32.5",  // 直接要的
        "mlx-audio": "0.6.8",  // 直接要的
        "mlx-metal": "0.32.5",
        "pycparser": "3.12",
        "sentencepiece": "0.2.3",
        "sounddevice": "0.5.6",
        "truststore": "0.10.5",
        // 只有识别图片文字要的（4 样；2027-01-02 在空环境里照直接要的那几样装一遍列出来的）
        "flatbuffers": "26.12.11",
        "onnxruntime": "1.32.0",  // 直接要的
        "opencv-python-headless": "5.1.0.95",  // 直接要的
        "protobuf": "7.37.1",
    ]
}
