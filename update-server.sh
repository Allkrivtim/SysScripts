#!/usr/bin/env bash
set -e

apt update
apt full-upgrade -y
apt autoremove --purge -y
apt autoclean
