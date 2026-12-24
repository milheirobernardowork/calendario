#!/bin/bash
# Compila a versão web (modo local, sem Supabase) para experimentar num
# artefacto do Claude antes de compilar para Windows/Android. O artefacto não
# deixa ir buscar fontes à internet, por isso as fontes de emojis e símbolos
# ficam junto da app (pasta gfonts/).
set -e
cd "$(dirname "$0")/.."
flutter build web --release --no-web-resources-cdn --pwa-strategy=none \
  --dart-define=SUPABASE_URL=
cd build/web
rm -f canvaskit/*.symbols canvaskit/*/*.symbols canvaskit/skwasm* canvaskit/wimp*
rm -rf canvaskit/webparagraph assets/NOTICES .last_build_id flutter.js.map
sed -i 's|_flutter.loader.load();|_flutter.loader.load({config: {fontFallbackBaseUrl: "gfonts/"}});|' flutter_bootstrap.js
sed -i 's|<base href="/">||; s|<meta name="description" content="A new Flutter project.">|<meta name="viewport" content="width=device-width, initial-scale=1.0">|' index.html
sed -i 's|<title>WolfCal</title>|<title>WolfCal</title>\n  <meta name="claude:search" content="Versão de teste da app WolfCal: calendário, tarefas, eventos, workspace e objetivos. Permite experimentar a app no navegador antes de instalar uma nova versão no Windows ou Android. Interface Material com barra lateral e cores por categoria.">|' index.html
get() { mkdir -p "gfonts/$(dirname "$1")"; curl -sf -o "gfonts/$1" "https://fonts.gstatic.com/s/$1"; }
get notosanssymbols2/v25/I_uyMoGduATTei9eI8daxVHDyfisHr71-vrgfE71.woff2
get notosanssc/v40/k3kCo84MPvpLmixcA63oeAL7Iqp5IZJF9bmaG9_FnYkldv7JjxkkgFsFSSOPMOkySAZ73y9ViAt3acb8NexQ2w.87.woff2
for i in $(seq 0 9); do
  get notocoloremoji/v39/Yq6P-KqIXTD0t4D9z1ESnKM3-HpFabsE4tq3luCC7p-aXxcn.$i.woff2
done
du -sh .
