# ML environment setup

Скрипты для настройки окружения машинного обучения на серверах с GPU NVIDIA.
Каждый компонент — отдельный скрипт. Поддерживаются Debian/Ubuntu и RHEL/Rocky/Alma/CentOS/Fedora
(openSUSE/SLES — best-effort). ОС и версия CUDA определяются автоматически.

## Состав

| Скрипт | Что ставит |
| --- | --- |
| `common.sh` | Общие функции (не запускается напрямую) |
| `install-cuda.sh` | Драйвер NVIDIA + CUDA Toolkit |
| `install-python.sh` | Python 3.12 + venv в `/opt/ml/venv` |
| `install-pytorch.sh` | torch, torchvision, torchaudio (сборка под CUDA) |
| `install-jupyter.sh` | JupyterLab, Notebook, ipykernel |
| `install-numpy.sh` | NumPy |
| `install-pandas.sh` | Pandas |
| `install-scikit-learn.sh` | Scikit-Learn |
| `install-matplotlib.sh` | Matplotlib |
| `install-all.sh` | Всё по очереди |

## Быстрый старт

```bash
sudo ./install-all.sh          # всё сразу
# или по отдельности, важен порядок: cuda -> python -> остальное
sudo ./install-cuda.sh
sudo ./install-python.sh
sudo ./install-pytorch.sh
```

После установки драйвера CUDA нужна **перезагрузка**. Затем:

```bash
source /opt/ml/venv/bin/activate
python -c "import torch; print(torch.cuda.is_available())"
```

## Порядок и зависимости

1. `install-cuda.sh` — драйвер + toolkit (требует reboot).
2. `install-python.sh` — Python 3.12 и создание venv (от него зависят все pip-скрипты).
3. Любые pip-скрипты (`pytorch`, `jupyter`, `numpy`, …) ставят пакеты в этот venv.

## Настройка через переменные окружения

| Переменная | По умолчанию | Назначение |
| --- | --- | --- |
| `ML_PREFIX` | `/opt/ml` | Корневой каталог |
| `ML_VENV` | `$ML_PREFIX/venv` | Путь до venv |
| `PY_VERSION` | `3.12` | Версия Python |
| `CUDA_TOOLKIT_PKG` | `cuda-toolkit` | Пакет тулкита (можно зафиксировать: `cuda-toolkit-12-6`) |
| `INSTALL_DRIVER` | `1` | `0` — ставить только toolkit, без драйвера |
| `PIP_INDEX_TORCH` | (авто) | Принудительный index-url для PyTorch (напр. `.../whl/cu121`) |
| `SKIP_CUDA` | `0` | `1` — `install-all.sh` пропускает установку CUDA |

Пример: своя версия CUDA и без драйвера (драйвер уже стоит):

```bash
INSTALL_DRIVER=0 CUDA_TOOLKIT_PKG=cuda-toolkit-12-4 sudo -E ./install-cuda.sh
```

> При запуске с `sudo -E` переменные окружения пробрасываются внутрь.

## Замечания

- Запускайте все скрипты одинаково (всё под `sudo` либо всё от одного пользователя),
  чтобы venv в `/opt/ml` оставался доступным на запись.
- Версия PyTorch подбирается по версии CUDA из `nvcc`/`nvidia-smi`. Если GPU не найден —
  ставится CPU-сборка.
- При Secure Boot модуль драйвера нужно подписать (MOK enrollment) после reboot.
