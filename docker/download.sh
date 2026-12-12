#!/usr/bin/env bash
# Download Hadoop, Pig and Hive into docker/downloads/ (resumable) and check them
# against Apache's published checksums. Run once before `docker compose build`.
# archive.apache.org is very slow, so these come from mirrors; change them if one is slow for you.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p downloads && cd downloads

curl -fL -C - -o hadoop-3.3.6.tar.gz https://mirrors.aliyun.com/apache/hadoop/common/hadoop-3.3.6/hadoop-3.3.6.tar.gz
curl -fL -C - -o pig-0.17.0.tar.gz https://mirrors.aliyun.com/apache/pig/pig-0.17.0/pig-0.17.0.tar.gz
curl -fL -C - -o apache-hive-3.1.3-bin.tar.gz https://mirror.lyrahosting.com/apache/hive/hive-3.1.3/apache-hive-3.1.3-bin.tar.gz

echo "de3eaca2e0517e4b569a88b63c89fae19cb8ac6c01ff990f1ff8f0cc0f3128c8e8a23db01577ca562a0e0bb1b4a3889f8c74384e609cd55e537aada3dcaa9f8a  hadoop-3.3.6.tar.gz" | sha512sum -c
echo "da76998409fe88717b970b45678e00d4  pig-0.17.0.tar.gz" | md5sum -c
echo "0c9b6a6359a7341b6029cc9347435ee7b379f93846f779d710b13f795b54bb16  apache-hive-3.1.3-bin.tar.gz" | sha256sum -c
