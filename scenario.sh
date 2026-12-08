#!/usr/bin/env bash
# Scenario complet du TP6 : lance les six programmes, rejoue les tableaux C.5, D.4, D.5, E.1, E.2
# et les questions D.1/D.2 ; ecrit les sorties dans sorties/*.txt (rendues ensuite en images).
cd "$(dirname "$0")"
ROOT=$PWD
source ../tools/svc.sh >/dev/null
source ../tools/curl_lib.sh
SVC_DIR=$ROOT/logs; mkdir -p logs sorties
P=calculatrice-spring-cloud
jar() { echo "$P/$1/target/$1-0.0.1-SNAPSHOT.jar"; }
REPO=$ROOT/calculatrice-config-repo
GRPC="java -cp outils/grpc-client/target/grpc-client-1.0.jar;$(cat outils/grpc-client/cp.txt) outil.GrpcClient"
g() { echo; echo "\$ grpc $1 $2 ${3:+'$3'}"; $GRPC "$@" 2>&1 | grep -v "^WARNING\|^SLF4J"; }
post() { t -X POST "$1" -H "$J" -d "$2"; }
traces() { grep -h "\] gRPC" logs/calcul8081.log logs/calcul8083.log 2>/dev/null | sort -t' ' -k1,1 >/dev/null; }
mark() { for f in calcul8081 calcul8083 historique; do echo "----- $1" >> logs/$f.log; done; }
since() { awk -v m="----- $2" '$0==m{f=1;next} f' logs/$1.log | grep -E "$3"; }
refresh() { curl -s -X POST "http://localhost:$1/actuator/refresh"; echo; }

for p in 8888 8082 8083 8081 9999 8761 9091 9093; do svc_kill_port $p >/dev/null; done
rm -f logs/*.log
svc_start eureka "$(jar eureka-service)"; svc_wait http://localhost:8761 120
svc_start config "$(jar config-service)" --spring.cloud.config.server.git.uri=file:///C:/Users/kash_talel/microservices/TP6/calculatrice-config-repo
svc_wait http://localhost:9999/actuator/health 120
svc_start calcul8081 "$(jar calcul-service)"; svc_wait http://localhost:8081/calcul/config 120
svc_start calcul8083 "$(jar calcul-service)" --server.port=8083 --spring.grpc.server.port=9093; svc_wait http://localhost:8083/calcul/config 120
svc_start historique "$(jar historique-service)"; svc_wait http://localhost:8082/operations/config 120
sleep 15

# ---------- C.4 : verifications
{ section "C.4 verifications"
  t "http://localhost:9999/calcul-service/default"
  t "http://localhost:8081/calcul/somme?a=2&b=3"
  t "http://localhost:8761/eureka/apps/CALCUL-SERVICE"
  echo; echo '$ curl -i http://localhost:9091   (navigateur : HTTP/1.1 sur un port gRPC)'; curl -s -i --max-time 5 http://localhost:9091 2>&1 | head -5; echo "(code de sortie curl : $?)"
} > sorties/c4.txt 2>&1

# ---------- C.5 : appels gRPC directs (remplace Postman)
{ section "C.5 reflexion"
  g list localhost:9091
  section "C.5 appels directs"
  g call localhost:9091 '{"operateur":"somme","a":8,"b":2}'
  g call localhost:9093 '{"operateur":"produit","a":6,"b":7}'
  g call localhost:9091 '{"operateur":"division","a":7,"b":2}'
  g call localhost:9091 '{"operateur":"division","a":7,"b":0}'
  g call localhost:9091 '{"operateur":"racine","a":9,"b":0}'
  g call localhost:9091 '{"operateur":"somme","a":5000,"b":1}'
  g call localhost:9091 '{"operateur":"somme"}'
  section "C.5 comparaison REST"
  t "http://localhost:8081/calcul/somme?a=8&b=2"
} > sorties/c5.txt 2>&1

# ---------- D.4 : historique-service client gRPC
mark d4
{ section "D.4 historique-service (port 8082)"
  post http://localhost:8082/operations '{"operateur":"somme","a":8,"b":2}'
  post http://localhost:8082/operations '{"operateur":"produit","a":6,"b":7}'
  post http://localhost:8082/operations '{"operateur":"division","a":7,"b":2}'
  post http://localhost:8082/operations '{"operateur":"division","a":7,"b":0}'
  post http://localhost:8082/operations '{"operateur":"racine","a":9,"b":0}'
  post http://localhost:8082/operations '{"operateur":"produit","a":5000,"b":2}'
  t http://localhost:8082/operations
  t -X PUT http://localhost:8082/operations/2 -H "$J" -d '{"operateur":"somme","a":6,"b":7}'
} > sorties/d4.txt 2>&1
sleep 1
{ section "D.4 consoles"
  echo '$ console historique-service'; since historique d4 "gRPC ->|nouveau canal"
  echo '$ console calcul-service 8081'; since calcul8081 d4 "\] gRPC"
  echo '$ console calcul-service 8083'; since calcul8083 d4 "\] gRPC"
} > sorties/d4-consoles.txt

# ---------- Question D.1 : six fois la requete 1
mark d1
{ section "Question D.1 : six envois de la requete 1"
  for i in 1 2 3 4 5 6; do curl -s -X POST http://localhost:8082/operations -H "$J" -d '{"operateur":"somme","a":8,"b":2}'; echo; done
} > sorties/qd1.txt
sleep 1
{ echo '$ console historique-service'; since historique d1 "gRPC ->|nouveau canal"
  echo '$ console calcul-service 8081'; since calcul8081 d1 "\] gRPC"
  echo '$ console calcul-service 8083'; since calcul8083 d1 "\] gRPC"
  echo '$ nombre total de canaux crees depuis le demarrage'; grep -c "nouveau canal" logs/historique.log
} >> sorties/qd1.txt

# ---------- Question D.2 : cle de metadonnee mal orthographiee
svc_kill_port 8082 >/dev/null
svc_start historique-d2 "$(jar historique-service)" -Dtp6.cle-grpc=grpc.prt; svc_wait http://localhost:8082/operations/config 120; sleep 12
{ section "Question D.2 : cle grpc.prt"
  post http://localhost:8082/operations '{"operateur":"somme","a":8,"b":2}'
  post http://localhost:8082/operations '{"operateur":"somme","a":8,"b":2}'
  echo; echo '$ console historique-service'; grep -E "gRPC ->|nouveau canal" logs/historique-d2.log
  echo; echo '$ netstat : qui ecoute sur le port 9090 ?'; netstat -ano | grep -E "[:.]9090 .*LISTENING" || echo "(personne)"
} > sorties/qd2.txt 2>&1
svc_kill_port 8082 >/dev/null
svc_start historique "$(jar historique-service)"; svc_wait http://localhost:8082/operations/config 120; sleep 12
curl -s -X POST http://localhost:8082/operations -H "$J" -d '{"operateur":"somme","a":8,"b":2}' >/dev/null

# ---------- D.5 : arret de l'instance 8083
svc_kill_port 8083 >/dev/null
{ section "D.5 juste apres l'arret de 8083"
  for i in 1 2 3 4; do echo "\$ POST /operations (envoi $i, t=$(date +%T))"; curl -s -w "  -> HTTP %{http_code}" -X POST http://localhost:8082/operations -H "$J" -d '{"operateur":"somme","a":8,"b":2}'; echo; done
  sleep 40
  section "D.5 40 s plus tard"
  for i in 1 2 3 4; do echo "\$ POST /operations (envoi $i, t=$(date +%T))"; curl -s -w "  -> HTTP %{http_code}" -X POST http://localhost:8082/operations -H "$J" -d '{"operateur":"somme","a":8,"b":2}'; echo; done
} > sorties/d5.txt 2>&1
svc_start calcul8083 "$(jar calcul-service)" --server.port=8083 --spring.grpc.server.port=9093; svc_wait http://localhost:8083/calcul/config 120
sleep 15
{ section "D.5 apres relance de 8083"
  for i in 1 2 3 4; do curl -s -w "  -> HTTP %{http_code}" -X POST http://localhost:8082/operations -H "$J" -d '{"operateur":"somme","a":8,"b":2}'; echo; done
  echo; echo '$ console historique-service (derniers appels)'; grep -E "gRPC ->" logs/historique.log | tail -4
} >> sorties/d5.txt 2>&1

# ---------- E.1 : a travers la passerelle
svc_start gateway "$(jar gateway-service)"; svc_wait http://localhost:8888/actuator/gateway/routes 120; sleep 15
mark e1
{ section "E.1 a travers la passerelle (8888)"
  post http://localhost:8888/historique-service/operations '{"operateur":"soustraction","a":10,"b":4}'
  t "http://localhost:8888/calcul-service/calcul/somme?a=2&b=3"
  t http://localhost:8888/historique-service/operations
  echo; echo '$ curl -s http://localhost:8888/actuator/gateway/routes   (identifiants et URI des routes)'
  curl -s http://localhost:8888/actuator/gateway/routes | python -c "import json,sys;[print(' ',r['route_id'],'->',r['uri']) for r in json.load(sys.stdin)]"
} > sorties/e1.txt 2>&1
sleep 1
{ echo '$ consoles'; since calcul8081 e1 "\] (gRPC|somme)"; since calcul8083 e1 "\] (gRPC|somme)"; } >> sorties/e1.txt

# ---------- E.2 : limite 500 dans le depot, refresh de 8081 seulement
sed -i 's/^calcul.max-operande=.*/calcul.max-operande=500/; s/^calcul.message=.*/calcul.message=Limite abaissee a 500 (TP6, E.2)/' $REPO/calcul-service.properties
git -C $REPO commit -qam "Limite de calcul-service abaissee a 500"
mark e2
{ section "E.2 commit + refresh de 8081 seulement"
  echo '$ curl -X POST http://localhost:8081/actuator/refresh'; refresh 8081
  g call localhost:9091 '{"operateur":"somme","a":600,"b":1}'
  g call localhost:9093 '{"operateur":"somme","a":600,"b":1}'
  section "E.2 requete 3 : quatre envois a historique-service"
  for i in 1 2 3 4; do curl -s -w "  -> HTTP %{http_code}" -X POST http://localhost:8082/operations -H "$J" -d '{"operateur":"somme","a":600,"b":1}'; echo; done
  section "E.2 requete 4 : refresh de 8083 puis quatre envois"
  echo '$ curl -X POST http://localhost:8083/actuator/refresh'; refresh 8083
  for i in 1 2 3 4; do curl -s -w "  -> HTTP %{http_code}" -X POST http://localhost:8082/operations -H "$J" -d '{"operateur":"somme","a":600,"b":1}'; echo; done
} > sorties/e2.txt 2>&1
sed -i 's/^calcul.max-operande=.*/calcul.max-operande=2000/; s/^calcul.message=.*/calcul.message=Limite remise a 2000 (fin du TP6)/' $REPO/calcul-service.properties
git -C $REPO commit -qam "Limite de calcul-service remise a 2000"
{ section "E.2 remise a 2000"; echo '$ refresh 8081'; refresh 8081; echo '$ refresh 8083'; refresh 8083; } >> sorties/e2.txt

git -C $REPO log --oneline > sorties/git-log.txt
echo FIN
