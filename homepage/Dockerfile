# Homepage: o código vem do repo HomePageServer, clonado em src/ pelo update.sh.
# Este repo cuida só do container, da lista de serviços e dos ícones.
FROM docker.io/library/node:24-alpine AS build
WORKDIR /app
# Dependências numa camada própria: só reinstalam quando o package-lock muda
COPY src/package.json src/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY src/ ./
RUN npm run build -- --configuration production \
 && test -f dist/HomePage/browser/index.html

FROM docker.io/library/nginx:alpine
COPY --from=build /app/dist/HomePage/browser/ /usr/share/nginx/html/
# Substitui o default.conf da imagem (que escutaria na porta 80 do host, pela rede host)
COPY nginx.conf /etc/nginx/conf.d/default.conf
# A pasta do services-user.json vem do host (./user) com o dono do host. A imagem roda os
# scripts de /docker-entrypoint.d como root antes do nginx: este passa a pasta para o
# usuário dos workers, que gravam o arquivo.
COPY --chmod=755 10-user-dir.sh /docker-entrypoint.d/10-user-dir.sh
# Login do player de música no Navidrome (token gerado a cada start, ver o script)
COPY --chmod=755 20-navidrome-auth.sh /docker-entrypoint.d/20-navidrome-auth.sh
