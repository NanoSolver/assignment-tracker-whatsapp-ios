FROM node:24-bookworm
WORKDIR /srv/listener
RUN git config --global url.https://github.com/.insteadOf ssh://git@github.com/ && mkdir /data && chown node:node /data
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund
COPY src ./src
ENV NODE_ENV=production CLOUD_DATA=/data PORT=3000
USER node
CMD ["node","src/index.js"]
