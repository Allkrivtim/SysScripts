# Установка Kubernetes через kubeadm

Два скрипта устанавливают кластер Kubernetes на Ubuntu/Debian с `containerd`:

- `install-control-plane.sh` — инициализирует control plane и устанавливает Calico;
- `install-node.sh` — устанавливает компоненты worker-ноды; подключение выполняется только с `--join`.

По умолчанию устанавливаются Kubernetes `v1.36` из `pkgs.k8s.io` и Calico `v3.32.1`.

## Требования

- Ubuntu или Debian с systemd;
- root/sudo и доступ в интернет;
- уникальный hostname на каждой машине;
- минимум 2 CPU и 2 GiB RAM для control plane;
- полная сетевая связность между нодами;
- Pod CIDR `192.168.0.0/16` не должен пересекаться с сетью хостов.

Скрипты отключают swap, включают необходимые модули/sysctl, устанавливают `containerd`,
`kubelet`, `kubeadm` и `kubectl`. Если существующая конфигурация containerd несовместима,
её копия сохраняется в `/etc/containerd/config.toml.pre-kubernetes`.

## Control plane

Скопируйте каталог `kubernetes` на сервер и выполните:

```bash
cd kubernetes
sudo ./install-control-plane.sh
```

Если сервер имеет несколько сетевых интерфейсов, явно задайте внутренний IP:

```bash
sudo API_SERVER_ADVERTISE_ADDRESS=10.0.0.10 ./install-control-plane.sh
```

Для будущего HA-кластера сразу задайте стабильный endpoint балансировщика:

```bash
sudo \
  API_SERVER_ADVERTISE_ADDRESS=10.0.0.10 \
  CONTROL_PLANE_ENDPOINT=k8s-api.example.internal:6443 \
  ./install-control-plane.sh
```

Другую minor-версию Kubernetes и Pod CIDR можно выбрать так:

```bash
sudo KUBERNETES_MINOR=v1.35 POD_NETWORK_CIDR=10.244.0.0/16 ./install-control-plane.sh
```

В конце скрипт напечатает параметры подключения worker-ноды и сохранит стандартную
команду `kubeadm join` в `/root/kubeadm-join-command.txt` с правами `600`.

## Worker-нода

Для установки worker-ноды без подключения к кластеру:

```bash
cd kubernetes
sudo ./install-node.sh
```

Скрипт не запрашивает адрес control plane, token или CA hash и не выполняет `kubeadm join`.

Чтобы отдельно подключить уже установленную ноду, используйте значения, которые
напечатал control-plane-скрипт:

```bash
cd kubernetes
sudo ./install-node.sh --join \
  10.0.0.10:6443 \
  abcdef.0123456789abcdef \
  sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
```

Токен по умолчанию живёт 24 часа. Новый можно получить на control plane:

```bash
sudo kubeadm token create --ttl 24h --print-join-command
```

## Проверка

На control plane:

```bash
kubectl get nodes -o wide
kubectl get pods -A
kubectl get tigerastatus
```

Скрипты не меняют firewall. До запуска разрешите трафик по официальной таблице портов
Kubernetes; для Calico также обеспечьте сетевую связность между нодами согласно
выбранному dataplane. API server обычно слушает TCP `6443`, kubelet — TCP `10250`.
