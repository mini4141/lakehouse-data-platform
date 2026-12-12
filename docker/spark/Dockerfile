FROM apache/spark:3.5.3-scala2.12-java17-python3-ubuntu

USER root
COPY docker/spark/fetch_jars.py docker/spark/requirements.txt /tmp/build/
RUN python3 /tmp/build/fetch_jars.py /opt/spark/jars \
 && pip3 install --no-cache-dir -r /tmp/build/requirements.txt \
 && rm -rf /tmp/build
COPY jobs /opt/jobs
COPY tests /opt/tests
COPY db/tests /opt/db-tests
ENV PYTHONPATH=/opt/jobs:/opt/spark/python:/opt/spark/python/lib/py4j-0.10.9.7-src.zip
USER spark
