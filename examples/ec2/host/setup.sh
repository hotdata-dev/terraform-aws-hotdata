#!/bin/bash
# First boot (cloud-init, as root): the instance-store NVMe, single-node k3s
# on it for the hotdata-core chart, then the kubeconfig into SSM Parameter
# Store, where `terraform output kubeconfig_command` reads it. Log:
# /var/log/hotdata-test-setup.log.
set -euxo pipefail
# shellcheck disable=SC1091
. /etc/hotdata-test/env

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y curl mdadm xfsprogs
snap install aws-cli --classic

# The NVMe goes first and on every boot: k3s requires it, so k3s never runs
# with its data on the root disk.
install -m 0755 /opt/hotdata-test/local-disk.sh /usr/local/sbin/hotdata-local-disk
cat >/etc/systemd/system/hotdata-local-disk.service <<'UNIT'
[Unit]
Description=Mount the instance-store NVMe at /mnt/nvme for k3s
After=local-fs.target
Before=k3s.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/hotdata-local-disk

[Install]
WantedBy=multi-user.target
UNIT
mkdir -p /etc/systemd/system/k3s.service.d
cat >/etc/systemd/system/k3s.service.d/local-disk.conf <<'UNIT'
[Unit]
Requires=hotdata-local-disk.service
After=hotdata-local-disk.service
UNIT
systemctl daemon-reload
systemctl enable --now hotdata-local-disk.service

# On the NVMe: k3s's data (containerd's images and layers included), the
# kubelet's root (pod ephemeral storage: the read cache's emptyDir), and the
# local-path provisioner's volumes (the engine's and Redis's). k3s's bundled
# ingress controller and load balancer are off: the chart's Service is
# ClusterIP and you reach it with `kubectl port-forward`.
mkdir -p /etc/rancher/k3s
cat >/etc/rancher/k3s/config.yaml <<'CONF'
write-kubeconfig-mode: "0600"
disable: [traefik, servicelb]
data-dir: /mnt/nvme/k3s
default-local-storage-path: /mnt/nvme/k3s-storage
kubelet-arg:
  - root-dir=/mnt/nvme/kubelet
CONF
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="$K3S_VERSION" sh -
# Fail loudly into this log if k3s never comes up, rather than wait forever.
deadline=$((SECONDS + 600))
until k3s kubectl get nodes 2>/dev/null | grep -q ' Ready'; do
  if ((SECONDS > deadline)); then
    echo "ERROR: k3s did not report a Ready node within 10 minutes" >&2
    systemctl status k3s --no-pager || true
    journalctl -u k3s --no-pager -n 100 || true
    exit 1
  fi
  sleep 2
done

# The kubeconfig names https://127.0.0.1:6443, which is where an SSM port
# forward puts the API on your machine.
aws ssm put-parameter --region "$REGION" --name "$KUBECONFIG_PARAMETER" \
  --type SecureString --tier Advanced --overwrite \
  --value "file:///etc/rancher/k3s/k3s.yaml"

echo "setup done"
