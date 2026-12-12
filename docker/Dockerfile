# Single-node Hadoop 3.3.6 (HDFS + YARN + MapReduce), Pig 0.17.0 and Hive 3.1.3.
# Java 8, because Hive 3 does not run on newer Java.
FROM eclipse-temurin:8-jdk-jammy

RUN apt-get update \
 && apt-get install -y --no-install-recommends procps python3 \
 && rm -rf /var/lib/apt/lists/*

# Archives come from docker/downloads/ (run docker/download.sh first); ADD unpacks them.
ADD downloads/hadoop-3.3.6.tar.gz downloads/pig-0.17.0.tar.gz downloads/apache-hive-3.1.3-bin.tar.gz /opt/
RUN mv /opt/hadoop-3.3.6 /opt/hadoop \
 && mv /opt/pig-0.17.0 /opt/pig \
 && mv /opt/apache-hive-3.1.3-bin /opt/hive \
 # Hive 3.1.3 ships guava 19, Hadoop 3.3 needs guava 27: use Hadoop's copy.
 && rm /opt/hive/lib/guava-*.jar \
 && cp /opt/hadoop/share/hadoop/common/lib/guava-27*.jar /opt/hive/lib/

ENV HADOOP_HOME=/opt/hadoop \
    HADOOP_CONF_DIR=/opt/hadoop/etc/hadoop \
    HADOOP_MAPRED_HOME=/opt/hadoop \
    PIG_HOME=/opt/pig \
    HIVE_HOME=/opt/hive \
    HDFS_NAMENODE_USER=root HDFS_DATANODE_USER=root \
    YARN_RESOURCEMANAGER_USER=root YARN_NODEMANAGER_USER=root
ENV PATH=$PATH:$HADOOP_HOME/bin:$HADOOP_HOME/sbin:$PIG_HOME/bin:$HIVE_HOME/bin

COPY conf/*.xml $HADOOP_CONF_DIR/
COPY conf/hive-site.xml $HIVE_HOME/conf/
RUN rm $HADOOP_CONF_DIR/hive-site.xml \
 && echo "export JAVA_HOME=$JAVA_HOME" >> $HADOOP_CONF_DIR/hadoop-env.sh
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

WORKDIR /project
EXPOSE 9870 8088 19888
ENTRYPOINT ["/entrypoint.sh"]
