#!/usr/bin/env bash
# Rend les sorties en images (une par bloc) + capture navigateur de /eureka/apps/CALCUL-SERVICE + six consoles.
cd "$(dirname "$0")"
C=../tools/capture.py
F="Spring Boot 4.0.9 · Spring gRPC 1.0.3"
mk() { rm -rf "captures/$1"; python $C "sorties/$2" "captures/$1" --title "TP6 — $3 — Mahdi Ghozzi" --footer "$F" > /dev/null; }
mk b3 b3.txt "B.3 compilation et code genere"
mk c4 c4.txt "C.4 verifications"
mk c5 c5.txt "C.5 client gRPC (reflexion)"
mk d4 d4.txt "D.4 historique-service"
mk d4-consoles d4-consoles.txt "D.4 consoles"
mk qd1 qd1.txt "Question D.1"
mk qd2 qd2.txt "Question D.2"
mk d5 d5.txt "D.5 arret de 8083"
cat sorties/e1.txt sorties/e1-traces.txt > sorties/e1-complet.txt; mk e1 e1-complet.txt "E.1 passerelle"
mk e2 e2.txt "E.2 limite 500"
# capture navigateur : metadonnees grpc.port dans l'annuaire
python ../tools/browser.py http://localhost:8761/eureka/apps/CALCUL-SERVICE captures/c4/00-eureka-apps-calcul-service.png 900
# six consoles
strip() { sed -E 's/^(\S+)\s+(INFO|WARN)\s+[0-9]+ --- \[[^]]+\] \[\s*[^]]+\]\s*\S+\s*:\s*/\1  /' | cut -c1-190; }
{ for pair in "eureka:eureka-service (8761)" "config:config-service (9999)" "calcul8081:calcul-service 8081 / 9091" "calcul8083:calcul-service 8083 / 9093" "historique:historique-service (8082)" "gateway:gateway-service (8888)"; do
    f=${pair%%:*}; t=${pair#*:}; echo "===== $t"; echo "\$ java -jar ... ($t)"
    grep -hE "Located environment|started on port|gRPC Server started|registration status" logs/$f.log | head -5 | strip; done; } > sorties/consoles.txt
mk consoles consoles.txt "six consoles"
ls -R captures | grep -c png
