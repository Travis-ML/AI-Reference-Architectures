# One image for every slice 1 custom service. Standard library only.
ARG PYTHON_IMAGE
FROM ${PYTHON_IMAGE}
ARG CORPUS_SEED=1
RUN useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin tml
WORKDIR /app
COPY services/ /app/
COPY corpus/generate.py /app/corpus/generate.py
RUN python /app/corpus/generate.py --seed ${CORPUS_SEED} --out /app/corpus/corpus.json
USER tml
ENV PYTHONUNBUFFERED=1
