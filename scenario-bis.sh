#!/usr/bin/env bash
# Reprise de D.4 (consoles), question D.1, question D.2 et D.5 avec des extraits de console fiables
# (position dans le fichier relevee AVANT les requetes ; les journaux sont ecrits sans mode "append").
cd "$(dirname "$0")"
ROOT=$PWD
source ../tools/svc.sh >/dev/null
source ../tools/curl_lib.sh
SVC_DIR=$ROOT/logs
P=calculatrice-spring-cloud
jar() { echo "$P/$1/target/$1-0.0.1-SNAPSHOT.jar"; }
declare -A POS
mark() { for f in calcul8081 calcul8083 historique; do POS[$f]=$(wc -l < logs/$f.log); done; }
since() { tail -n +$((POS[$1]+1)) logs/$1.log | grep -E "$2"; }
consoles() {
  sleep 1
  echo '$ console historique-service'; since historique "gRPC ->|nouveau canal"
  echo '$ console calcul-service 8081'; since calcul8081 "\] gRPC"
  echo '$ console calcul-service 8083'; since calcul8083 "\] gRPC"
}
send() { curl -s -w "  -> HTTP %{http_code}" -X POST http://localhost:8082/operations -H "$J" -d "$1"; echo; }

# historique-service relance a neuf : numerotation depuis 1, aucun canal ouvert
svc_kill_port 8082 >/dev/null
svc_start historique "$(jar historique-service)"; svc_wait http://localhost:8082/operations/config 120; sleep 12

mark
{ section "D.4 requetes 1 a 3 : consoles"
  send '{"operateur":"somme","a":8,"b":2}'
  send '{"operateur":"produit","a":6,"b":7}'
  send '{"operateur":"division","a":7,"b":2}'
  consoles
} > sorties/d4-consoles.txt

mark
{ section "Question D.1 : six envois de la requete 1"
  for i in 1 2 3 4 5 6; do send '{"operateur":"somme","a":8,"b":2}'; done
  consoles
  echo '$ canaux crees depuis le demarrage de historique-service'; grep "nouveau canal" logs/historique.log
} > sorties/qd1.txt

# Question D.2 : cle de metadonnee mal orthographiee (propriete systeme lue par CalculGrpcClient)
svc_kill_port 8082 >/dev/null
JAVA_TOOL_OPTIONS=-Dtp6.cle-grpc=grpc.prt svc_start historique-d2 "$(jar historique-service)"
svc_wait http://localhost:8082/operations/config 120; sleep 12
{ section "Question D.2 : cle grpc.prt (repli sur 9090)"
  echo '$ java -Dtp6.cle-grpc=grpc.prt -jar historique-service.jar'; grep -m1 "Picked up JAVA_TOOL_OPTIONS" logs/historique-d2.log
  t -X POST http://localhost:8082/operations -H "$J" -d '{"operateur":"somme","a":8,"b":2}'
  t -X POST http://localhost:8082/operations -H "$J" -d '{"operateur":"somme","a":8,"b":2}'
  echo; echo '$ console historique-service'; grep -E "gRPC ->|nouveau canal" logs/historique-d2.log
  echo; echo '$ netstat : qui ecoute sur le port 9090 ?'; netstat -ano | grep -E "[:.]9090 .*LISTENING" || echo "(personne : connexion refusee)"
} > sorties/qd2.txt 2>&1
svc_kill_port 8082 >/dev/null
svc_start historique "$(jar historique-service)"; svc_wait http://localhost:8082/operations/config 120; sleep 12

# D.5 : arret de l'instance 8083 (arret force : taskkill /F, sans desinscription d'Eureka)
send '{"operateur":"somme","a":1,"b":1}' >/dev/null; send '{"operateur":"somme","a":1,"b":1}' >/dev/null
T0=$(date +%s)
svc_kill_port 8083 >/dev/null
burst() { section "D.5 t = $(( $(date +%s) - T0 )) s apres l'arret de 8083"; for i in 1 2 3 4; do send '{"operateur":"somme","a":8,"b":2}'; done; }
{ burst; sleep 40; burst; sleep 45; burst
  echo; echo '$ console historique-service (12 derniers appels)'; grep -E "gRPC ->" logs/historique.log | tail -12
} > sorties/d5.txt 2>&1
svc_start calcul8083 "$(jar calcul-service)" --server.port=8083 --spring.grpc.server.port=9093; svc_wait http://localhost:8083/calcul/config 120
sleep 45
mark
{ section "D.5 apres relance de 8083 (45 s)"; for i in 1 2 3 4; do send '{"operateur":"somme","a":8,"b":2}'; done; consoles; } >> sorties/d5.txt 2>&1
echo FIN-BIS
