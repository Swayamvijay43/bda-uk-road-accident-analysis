#!/usr/bin/env bash
# Start HDFS, YARN and the job history server without ssh, then keep the container alive.
set -e

if [ ! -d /data/nn/current ]; then
  echo "Formatting NameNode (first start)"
  hdfs namenode -format -force -nonInteractive
fi

hdfs --daemon start namenode
hdfs --daemon start datanode
yarn --daemon start resourcemanager
yarn --daemon start nodemanager
mapred --daemon start historyserver

hdfs dfsadmin -safemode wait
hdfs dfs -mkdir -p /tmp /user/root /user/hive/warehouse
hdfs dfs -chmod -R 1777 /tmp

if [ ! -d /data/metastore_db ]; then
  echo "Initialising Hive metastore (first start)"
  (cd /data && schematool -dbType derby -initSchema)
fi

echo "Hadoop is up. NameNode UI :9870, YARN UI :8088, History UI :19888"
exec tail -f /dev/null
