# TP6 gRPC : la « Calculatrice » avec gRPC et Protocol Buffers

**Matière :** Architecture MicroServices, MPSRCC1, FSS, 2026-2027
**Étudiant :** Mahdi Ghozzi

| Outil | Version |
|---|---|
| JDK / Maven | 17 (Temurin 17.0.21) / 3.9.16 |
| Spring Boot / Spring Cloud | 4.0.9 / 2025.1.5 |
| Spring gRPC | 1.0.3 (gRPC Java 1.77.1, Protobuf 4.33.4) |
| Plugin protoc | `io.github.ascopes:protobuf-maven-plugin` 4.0.3 |

> **Méthode.** Le script [`scenario.sh`](scenario.sh) lance les six programmes dans l'ordre et rejoue tous les tableaux. Le script [`scenario-bis.sh`](scenario-bis.sh) reprend les consoles D.4, les questions D.1 et D.2 et l'expérience D.5 (voir la remarque en D.5). Les sorties brutes sont dans [`sorties/`](sorties) et rendues en images dans `captures/`. Seules les captures demandées par l'énoncé sont incluses.
>
> **Postman.** Postman n'est pas installé sur ma machine. Je l'ai remplacé par un petit client gRPC en ligne de commande, [`outils/grpc-client`](outils/grpc-client), écrit pour ce TP et compilé à partir du **même `calcul.proto`**. Il fait exactement ce que fait Postman en mode gRPC : il liste les services par **réflexion** (`grpc.reflection.v1`, sans le `.proto`), envoie un message JSON converti en Protobuf, puis affiche le statut gRPC, la réponse, la taille des messages et la durée.
>
> **Partie optionnelle.** Le flux serveur de l'étape E.3 (« pour aller plus loin ») n'a pas été réalisé.

## Contenu du dépôt

```
calculatrice-spring-cloud/
├── eureka-service/  config-service/  gateway-service/      inchangés (TP4, TP5)
├── calcul-service/
│   ├── src/main/proto/calcul.proto                          le CONTRAT
│   └── src/main/java/com/exemple/calcul/rpc/
│       ├── CalculGrpcService.java                           @GrpcService, étend CalculGrpc.CalculImplBase
│       └── CalculGrpcConfig.java                            GrpcExceptionHandler -> INVALID_ARGUMENT
└── historique-service/
    ├── src/main/proto/calcul.proto                          copie identique
    └── src/main/java/com/exemple/historique/client/
        ├── CalculGrpcClient.java                            DiscoveryClient + tour de rôle + un canal par instance
        └── CalculClient.java                                l'ancienne interface OpenFeign, conservée (question D.3)
calculatrice-config-repo.zip                                 dépôt de configuration AVEC son .git
outils/grpc-client/                                          client gRPC de test (remplace Postman)
```

`git log --oneline` du dépôt de configuration (les commits du TP6 sont en haut) :

```
62f5336 Limite de calcul-service remise a 2000
99fc0a3 Limite de calcul-service abaissee a 500
e078990 Port gRPC de calcul-service publie dans Eureka
9d5f14a TP6 prerequis : message de calcul-service
fe46089 TP6 prerequis : historique remis a 50 operations (profil default)
96cebf6 Question E.3 : message modifie puis valide
cbbd8b5 Limite d'historique-service abaissee a 2, nom d'equipe modifie
fbbb049 Limite de calcul-service relevee a 2000
1b63a62 Configuration initiale de la calculatrice
```

## Partie A : questions de conception

1. **Le contrat.** C'est le fichier `calcul.proto`, présent dans les deux modules. Une incohérence est détectée **à la compilation** : `protoc` génère les classes, et un nom de méthode, un type ou un champ qui ne correspond pas devient une erreur `javac` dans `CalculGrpcService` ou `CalculGrpcClient`. Au TP4, la même faute ne se voyait qu'à l'**exécution** (404).
2. **Le port gRPC.** Chaque instance de calcul-service le publie dans ses **métadonnées Eureka** (`eureka.instance.metadata-map.grpc.port=${spring.grpc.server.port}`). historique-service le lit dans `ServiceInstance.getMetadata()`. Si on oubliait de le publier, le client utiliserait sa valeur de repli (9090), où rien n'écoute : `UNAVAILABLE`, et donc 503 (vérifié à la question D.2).
3. **Les clients REST ne sont pas affectés.** Le serveur gRPC écoute sur un **autre port** (Netty, 9091/9093), et l'API REST, Tomcat et la passerelle sont inchangés (vérifié en C.4 et E.1). On change le protocole interne d'un service sans toucher à ses clients : chaque microservice évolue indépendamment derrière son interface publique.
4. **Ce qui va dans le dépôt.** Le **port** gRPC est propre à chaque instance, comme `server.port` : il reste **local** (fichier du module, ou ligne de commande pour 9093). La ligne qui le **publie** est la même pour toutes les instances, puisque `${...}` est résolu par chacune : elle va dans le **dépôt** (`calcul-service.properties`), comme `instance-id`. C'est vérifié en C.4 : 9091 et 9093 apparaissent tous les deux dans l'annuaire.

## Partie B : le contrat `calcul.proto`

[`calcul.proto`](calculatrice-spring-cloud/calcul-service/src/main/proto/calcul.proto) est conforme à l'énoncé. Les ajouts au `pom.xml` sont les suivants : `spring-grpc.version` 1.0.3, `protobuf.version` 4.33.4, `grpc.version` 1.77.1, le starter serveur et `grpc-services`, le BOM `spring-grpc-dependencies` et le plugin `protobuf-maven-plugin`.

### B.3 : `mvn clean compile` et code généré

![01-b-3-mvn-clean-compile](captures/b3/01-b-3-mvn-clean-compile.png)

![02-b-3-mvn-clean-compile](captures/b3/02-b-3-mvn-clean-compile.png)

![03-b-3-code-genere-calculgrpc-java](captures/b3/03-b-3-code-genere-calculgrpc-java.png)

![04-b-3-code-genere-calculgrpc-java](captures/b3/04-b-3-code-genere-calculgrpc-java.png)

**Question B.1.**
- *Numéros échangés* (`resultat = 3`, `b = 4` côté serveur, client non recompilé) : sur le réseau ne voyagent que les numéros. Le client lirait le champ 3 (un `double` envoyé en *fixed64*) comme son `b` (*varint* attendu). Ce type de fil incompatible est ignoré ou corrompu, et le champ 4 (`int32`) est lu comme `resultat`. Le client obtiendrait des valeurs **fausses, sans aucune erreur**.
- *Renommer* `resultat` en `valeur` sans changer son numéro ne casse **rien** : le nom n'est jamais transmis, seul le code source change.
- *Règle* : on ne change **jamais** le numéro ni le type d'un champ déployé. On peut renommer, ajouter un champ avec un **nouveau** numéro, et réserver (`reserved 4;`) les numéros des champs supprimés.

**Question B.2.** Deux copies du `.proto` peuvent **diverger** : un champ ajouté d'un seul côté compile très bien des deux côtés, puisque chaque module ne voit que sa copie, et l'incohérence ne se voit qu'à l'exécution. C'est le problème du TP4 qui revient. Il faut alors un module Maven **`calcul-api`**, ajouté au pom racine, qui contient **seulement** `src/main/proto/calcul.proto` et le plugin `protobuf-maven-plugin`, et produit un `.jar` de classes générées. `calcul-service` et `historique-service` le déclarent comme dépendance (`com.exemple:calcul-api`). Il n'y a plus qu'**une** copie, et un changement du contrat recompile les deux services ensemble.

## Partie C : calcul-service devient un serveur gRPC

[`CalculGrpcService`](calculatrice-spring-cloud/calcul-service/src/main/java/com/exemple/calcul/rpc/CalculGrpcService.java) et [`CalculGrpcConfig`](calculatrice-spring-cloud/calcul-service/src/main/java/com/exemple/calcul/rpc/CalculGrpcConfig.java) sont repris de l'énoncé (import de `Calculatrice` adapté au paquetage `service` du TP4). Fichier local : `spring.grpc.server.port=9091`. Dépôt : `eureka.instance.metadata-map.grpc.port=${spring.grpc.server.port}` (commit `Port gRPC de calcul-service publie dans Eureka`).

### C.4 : vérifications

![01-c-4-annuaire-metadonnees-des-instances](captures/c4-eureka/01-c-4-annuaire-metadonnees-des-instances.png)

![01-c-4-verifications-200](captures/c4/01-c-4-verifications-200.png)

![02-c-4-verifications-200](captures/c4/02-c-4-verifications-200.png)

![03-c-4-verifications-200](captures/c4/03-c-4-verifications-200.png)

![04-c-4-verifications](captures/c4/04-c-4-verifications.png)

<details><summary>Sortie complète de C.4</summary>

```
===== C.4 verifications

$ curl -i http://localhost:9999/calcul-service/default
HTTP/1.1 200 
Content-Type: application/json

{"name":"calcul-service","profiles":["default"],"label":null,"version":"e078990b7d76423397ece381ee5b34a008df64d8","state":"","propertySources":[{"name":"file:///C:/Users/kash_talel/microservices/TP6/calculatrice-config-repo/calcul-service.properties","source":{"calcul.max-operande":"2000","calcul.message":"Limite relevee a 2000 (TP5, E.1)","eureka.instance.metadata-map.grpc.port":"${spring.grpc.server.port}"}},{"name":"file:///C:/Users/kash_talel/microservices/TP6/calculatrice-config-repo/application.properties","source":{"eureka.instance.instance-id":"${spring.application.name}:${server.port}","eureka.instance.prefer-ip-address":"true","eureka.instance.lease-renewal-interval-in-seconds":"5","eureka.instance.lease-expiration-duration-in-seconds":"10","eureka.client.registry-fetch-interval-seconds":"5","spring.cloud.loadbalancer.cache.ttl":"5s","server.forward-headers-strategy":"framework","calculatrice.equipe":"Equipe Calculatrice - FSS (modification E.3)"}}]}

$ curl -i 'http://localhost:8081/calcul/somme?a=2&b=3'
HTTP/1.1 200 
Content-Type: text/plain;charset=UTF-8

5

$ curl -i http://localhost:8761/eureka/apps/CALCUL-SERVICE
HTTP/1.1 200 
Content-Type: application/xml

<application>
  <name>CALCUL-SERVICE</name>
  <instance>
    <instanceId>calcul-service:8083</instanceId>
    <hostName>169.254.83.107</hostName>
    <app>CALCUL-SERVICE</app>
    <ipAddr>169.254.83.107</ipAddr>
    <status>UP</status>
    <overriddenstatus>UNKNOWN</overriddenstatus>
    <port enabled="true">8083</port>
    <securePort enabled="false">443</securePort>
    <countryId>1</countryId>
    <dataCenterInfo class="com.netflix.appinfo.InstanceInfo$DefaultDataCenterInfo">
      <name>MyOwn</name>
    </dataCenterInfo>
    <leaseInfo>
      <renewalIntervalInSecs>5</renewalIntervalInSecs>
      <durationInSecs>10</durationInSecs>
      <registrationTimestamp>1796737126835</registrationTimestamp>
      <lastRenewalTimestamp>1796737161887</lastRenewalTimestamp>
      <evictionTimestamp>0</evictionTimestamp>
      <serviceUpTimestamp>1796737126835</serviceUpTimestamp>
    </leaseInfo>
    <metadata>
      <grpc.port>9093</grpc.port>
      <management.port>8083</management.port>
    </metadata>
    <homePageUrl>http://169.254.83.107:8083/</homePageUrl>
    <statusPageUrl>http://169.254.83.107:8083/actuator/info</statusPageUrl>
    <healthCheckUrl>http://169.254.83.107:8083/actuator/health</healthCheckUrl>
    <vipAddress>calcul-service</vipAddress>
    <secureVipAddress>calcul-service</secureVipAddress>
    <isCoordinatingDiscoveryServer>false</isCoordinatingDiscoveryServer>
    <lastUpdatedTimestamp>1796737126835</lastUpdatedTimestamp>
    <lastDirtyTimestamp>1796737126764</lastDirtyTimestamp>
    <actionType>ADDED</actionType>
  </instance>
  <instance>
    <instanceId>calcul-service:8081</instanceId>
    <hostName>169.254.83.107</hostName>
    <app>CALCUL-SERVICE</app>
    <ipAddr>169.254.83.107</ipAddr>
    <status>UP</status>
    <overriddenstatus>UNKNOWN</overriddenstatus>
    <port enabled="true">8081</port>
    <securePort enabled="false">443</securePort>
    <countryId>1</countryId>
    <dataCenterInfo class="com.netflix.appinfo.InstanceInfo$DefaultDataCenterInfo">
      <name>MyOwn</name>
    </dataCenterInfo>
    <leaseInfo>
      <renewalIntervalInSecs>5</renewalIntervalInSecs>
      <durationInSecs>10</durationInSecs>
      <registrationTimestamp>1796737112820</registrationTimestamp>
      <lastRenewalTimestamp>1796737162962</lastRenewalTimestamp>
      <evictionTimestamp>0</evictionTimestamp>
      <serviceUpTimestamp>1796737112820</serviceUpTimestamp>
    </leaseInfo>
    <metadata>
      <grpc.port>9091</grpc.port>
      <management.port>8081</management.port>
    </metadata>
    <homePageUrl>http://169.254.83.107:8081/</homePageUrl>
    <statusPageUrl>http://169.254.83.107:8081/actuator/info</statusPageUrl>
    <healthCheckUrl>http://169.254.83.107:8081/actuator/health</healthCheckUrl>
    <vipAddress>calcul-service</vipAddress>
    <secureVipAddress>calcul-service</secureVipAddress>
    <isCoordinatingDiscoveryServer>false</isCoordinatingDiscoveryServer>
    <lastUpdatedTimestamp>1796737112820</lastUpdatedTimestamp>
    <lastDirtyTimestamp>1796737112748</lastDirtyTimestamp>
    <actionType>ADDED</actionType>
  </instance>
</application>

$ curl -i http://localhost:9091   (navigateur : HTTP/1.1 sur un port gRPC)
(code de sortie curl : 0)
```

</details>

L'API REST répond toujours (`somme 2+3` donne `5`). `http://localhost:8761/eureka/apps/CALCUL-SERVICE` montre, pour chaque instance, `<grpc.port>9091</grpc.port>` et `<grpc.port>9093</grpc.port>`. Un client HTTP/1.1 sur 9091 n'obtient rien d'exploitable (le serveur attend la préface HTTP/2).

### C.5 : appels gRPC directs (réflexion, puis les 7 messages du tableau)

![01-c-5-reflexion](captures/c5/01-c-5-reflexion.png)

![02-c-5-appels-directs](captures/c5/02-c-5-appels-directs.png)

![03-c-5-appels-directs](captures/c5/03-c-5-appels-directs.png)

![04-c-5-appels-directs](captures/c5/04-c-5-appels-directs.png)

![05-c-5-appels-directs](captures/c5/05-c-5-appels-directs.png)

![06-c-5-appels-directs](captures/c5/06-c-5-appels-directs.png)

![07-c-5-appels-directs](captures/c5/07-c-5-appels-directs.png)

![08-c-5-appels-directs](captures/c5/08-c-5-appels-directs.png)

![09-c-5-comparaison-rest-200](captures/c5/09-c-5-comparaison-rest-200.png)

| N° | Adresse | Message | Statut gRPC | Réponse obtenue |
|---|---|---|---|---|
| 1 | `localhost:9091` | `{"operateur":"somme","a":8,"b":2}` | **0 OK** | `{"operateur":"somme","a":8,"b":2,"resultat":10.0,"port":8081}` |
| 2 | `localhost:9093` | `{"operateur":"produit","a":6,"b":7}` | **0 OK** | `{"operateur":"produit","a":6,"b":7,"resultat":42.0,"port":8083}` |
| 3 | `localhost:9091` | `{"operateur":"division","a":7,"b":2}` | **0 OK** | `{"operateur":"division","a":7,"b":2,"resultat":3.5,"port":8081}` |
| 4 | `localhost:9091` | `{"operateur":"division","a":7,"b":0}` | **3 INVALID_ARGUMENT** | Détail : Erreur : Division par 0 impossible |
| 5 | `localhost:9091` | `{"operateur":"racine","a":9,"b":0}` | **3 INVALID_ARGUMENT** | Détail : Erreur : Operateur inconnu : racine |
| 6 | `localhost:9091` | `{"operateur":"somme","a":5000,"b":1}` | **3 INVALID_ARGUMENT** | Détail : Erreur : operande hors limite (max 2000) |
| 7 | `localhost:9091` | `{"operateur":"somme"}` | **0 OK** | `{"operateur":"somme","port":8081}` |

Sur 9091, chaque appel trace `[calcul-service:8081] gRPC <op> a,b`. L'appel 2 (9093) est tracé par l'instance 8083 et sa réponse porte `"port":8083`. Les appels 4 à 6 ne produisent **aucune** trace : l'exception est levée avant (`verifierLimite`) ou pendant le calcul. L'appel 7 montre la règle de proto3 : `a` et `b` absents valent 0, et les champs à leur valeur par défaut (`a`, `b`, `resultat` = 0) **ne sont pas transmis**, d'où leur absence dans la réponse.

**Taille.** Un appel `Calculer` pèse **11 octets** à l'aller et **23 octets** au retour (messages Protobuf), auxquels s'ajoutent les en-têtes HTTP/2 compressés (HPACK). La requête REST équivalente renvoie des en-têtes texte (`Content-Type`, `Content-Length`, `Date`…) de plus d'une centaine d'octets pour un corps de 2 octets, sans compter la requête.

**Question C.1.** `CalculController` et `CalculGrpcService` sont deux **adaptateurs** vers la même `Calculatrice` injectée. Ils lisent une requête, appellent le métier et construisent une réponse. Ce qui les distingue :

| | CalculController (REST) | CalculGrpcService (gRPC) |
|---|---|---|
| Format | texte / JSON, paramètres dans l'URL | Protobuf binaire, messages typés |
| Erreurs | `ResponseEntity.badRequest()` (400 + corps) | exception, traduite en `INVALID_ARGUMENT` par `GrpcExceptionHandler` |
| Test | Swagger UI | Postman / client gRPC (réflexion) |

La logique de calcul reste dans `Calculatrice` pour être écrite **une seule fois** et servie par les deux portes d'entrée (et par une troisième au TP7). Pour ne pas dupliquer la **limite** et le **choix de l'opérateur**, on les placerait dans la couche métier : une méthode `Calculatrice.calculer(String operateur, int a, int b)` qui vérifie la limite (lue dans un bean `@ConfigurationProperties` partagé) et fait le `switch`. Les deux adaptateurs se réduisent alors à un appel et à la traduction des exceptions.

**Question C.2.** En gRPC, une erreur n'est **pas** un message `CalculReponse` : l'appel se termine par un **statut** (code + description) transmis dans les **trailers** HTTP/2 (`grpc-status: 3`, `grpc-message: Erreur : Division par 0 impossible`). Le stub bloquant lève alors une `StatusRuntimeException`, et le client lit le message avec `e.getStatus().getDescription()` et le code avec `e.getStatus().getCode()`.

**Question C.3.** Le serveur expose le service standard de **réflexion** (`grpc.reflection.v1.ServerReflection`, apporté par `grpc-services` et activé automatiquement par Spring gRPC). Le client lui demande la liste des services, puis le *FileDescriptor* qui contient `calcul.Calcul`. Il obtient ainsi les méthodes et le schéma des messages, ce qui lui permet de proposer un exemple. La capture de réflexion ci-dessus montre exactement ces informations. **En production**, c'est déconseillé : la réflexion décrit toute l'API à n'importe quel client du réseau, ce qui facilite la reconnaissance par un attaquant. On la désactive (`spring.grpc.server.reflection.enabled=false`) ou on la réserve à un réseau d'administration.

## Partie D : historique-service appelle calcul-service en gRPC

[`CalculGrpcClient`](calculatrice-spring-cloud/historique-service/src/main/java/com/exemple/historique/client/CalculGrpcClient.java) est repris de l'énoncé, avec une trace supplémentaire à la création de chaque canal (indication de la question D.1). [`OperationController`](calculatrice-spring-cloud/historique-service/src/main/java/com/exemple/historique/controller/OperationController.java) contient la nouvelle méthode `calculer`. Le test `null` du TP4 est conservé (`List.of(...).contains(null)` lève une NPE).

### D.4 : tests (historique-service, port 8082)

![01-d-4-historique-service-port-8082-201](captures/d4/01-d-4-historique-service-port-8082-201.png)

![02-d-4-historique-service-port-8082-201](captures/d4/02-d-4-historique-service-port-8082-201.png)

![03-d-4-historique-service-port-8082-201](captures/d4/03-d-4-historique-service-port-8082-201.png)

![04-d-4-historique-service-port-8082-400](captures/d4/04-d-4-historique-service-port-8082-400.png)

![05-d-4-historique-service-port-8082-400](captures/d4/05-d-4-historique-service-port-8082-400.png)

![06-d-4-historique-service-port-8082-400](captures/d4/06-d-4-historique-service-port-8082-400.png)

![07-d-4-historique-service-port-8082-200](captures/d4/07-d-4-historique-service-port-8082-200.png)

![08-d-4-historique-service-port-8082-200](captures/d4/08-d-4-historique-service-port-8082-200.png)

| N° | Requête | Statut | Réponse obtenue |
|---|---|---|---|
| 1 | `POST /operations` `{"operateur":"somme","a":8,"b":2}` | **201** | `{"id":1,"operateur":"somme","a":8,"b":2,"resultat":10.0}` |
| 2 | `POST /operations` `{"operateur":"produit","a":6,"b":7}` | **201** | `{"id":2,"operateur":"produit","a":6,"b":7,"resultat":42.0}` |
| 3 | `POST /operations` `{"operateur":"division","a":7,"b":2}` | **201** | `{"id":3,"operateur":"division","a":7,"b":2,"resultat":3.5}` |
| 4 | `POST /operations` `{"operateur":"division","a":7,"b":0}` | **400** | `{"erreur":"Erreur : Division par 0 impossible"}` |
| 5 | `POST /operations` `{"operateur":"racine","a":9,"b":0}` | **400** | `{"erreur":"Operateur inconnu : racine"}` |
| 6 | `POST /operations` `{"operateur":"produit","a":5000,"b":2}` | **400** | `{"erreur":"Erreur : operande hors limite (max 2000)"}` |
| 7 | `GET /operations`  | **200** | `[{"id":1,"operateur":"somme","a":8,"b":2,"resultat":10.0},{"id":2,"operateur":"produit","a":6,"b":7,"resultat":42.0},{"id":3,"operateur":"division"…` |
| 8 | `PUT /operations/2` `{"operateur":"somme","a":6,"b":7}` | **200** | `{"id":2,"operateur":"somme","a":6,"b":7,"resultat":13.0}` |

**Consoles (requêtes 1 à 3)** : historique-service crée un canal par instance (2 canaux), et les traces gRPC alternent entre les deux instances de calcul-service.

![01-d-4-requetes-1-a-3-consoles](captures/d4-consoles/01-d-4-requetes-1-a-3-consoles.png)

![02-d-4-requetes-1-a-3-consoles](captures/d4-consoles/02-d-4-requetes-1-a-3-consoles.png)

![03-d-4-requetes-1-a-3-consoles](captures/d4-consoles/03-d-4-requetes-1-a-3-consoles.png)

La requête 4 renvoie le message de `Calculatrice` (« **D**ivision par 0 impossible », avec une majuscule) et non celui du contrôleur REST du TP4 (« division par 0 impossible ») : c'est la duplication évoquée en C.1. La requête 5 est refusée par historique-service lui-même, sans aucun appel gRPC. La requête 8 (PUT) recalcule bien en gRPC.

**Question D.1.** Six envois de la requête 1 :

![01-question-d-1-six-envois-de-la-requete-1](captures/qd1/01-question-d-1-six-envois-de-la-requete-1.png)

![02-question-d-1-six-envois-de-la-requete-1](captures/qd1/02-question-d-1-six-envois-de-la-requete-1.png)

![03-question-d-1-six-envois-de-la-requete-1](captures/qd1/03-question-d-1-six-envois-de-la-requete-1.png)

![04-question-d-1-six-envois-de-la-requete-1](captures/qd1/04-question-d-1-six-envois-de-la-requete-1.png)

Les traces alternent **strictement** 8081 / 8083 / 8081… C'est le même résultat qu'au TP4 (question D.1, avec LoadBalancer), mais le tour de rôle est ici le compteur `AtomicInteger` de `CalculGrpcClient`. Chaque appel produit une ligne `gRPC -> …`, et **seulement deux canaux** ont été créés depuis le démarrage, un par adresse `hôte:909x` : ils sont réutilisés pour tous les appels suivants.

**Question D.2 : expérience, clé `grpc.prt`.** Pour ne pas maintenir deux versions du code, la clé lue par `CalculGrpcClient` peut être remplacée par une propriété système (`-Dtp6.cle-grpc=grpc.prt`, défaut `grpc.port`). Cela revient exactement à la faute de frappe demandée.

![01-question-d-2-cle-grpc-prt-repli-sur-9090](captures/qd2/01-question-d-2-cle-grpc-prt-repli-sur-9090.png)

![02-question-d-2-cle-grpc-prt-repli-sur-9090-503](captures/qd2/02-question-d-2-cle-grpc-prt-repli-sur-9090-503.png)

![03-question-d-2-cle-grpc-prt-repli-sur-9090-503](captures/qd2/03-question-d-2-cle-grpc-prt-repli-sur-9090-503.png)

![04-question-d-2-cle-grpc-prt-repli-sur-9090](captures/qd2/04-question-d-2-cle-grpc-prt-repli-sur-9090.png)

![05-question-d-2-cle-grpc-prt-repli-sur-9090](captures/qd2/05-question-d-2-cle-grpc-prt-repli-sur-9090.png)

On obtient **HTTP 503** `calcul-service injoignable (gRPC UNAVAILABLE)`. La métadonnée `grpc.prt` n'existe pas, donc `getOrDefault` renvoie la valeur de repli **9090**, le port par défaut de Spring gRPC. Or aucune instance n'écoute sur 9090 (elles écoutent sur 9091 et 9093) : la connexion est refusée, d'où `UNAVAILABLE`. Une valeur de repli silencieuse masque l'erreur de configuration. Il vaudrait mieux lever une exception explicite (« métadonnée grpc.port absente »). La bonne clé a ensuite été remise (relance sans la propriété).

**Question D.3.** Seule la méthode privée `calculer` et les imports changent. On passe de `CalculClient` (Feign) à `CalculGrpcClient`, et de `FeignException.BadRequest` / `FeignException` à `StatusRuntimeException` testé sur `Status.Code.INVALID_ARGUMENT`, plus `IllegalStateException`. Les méthodes `creer`, `lister`, `lire`, `modifier`, `supprimer` et la vérification `HistoriqueParams` sont inchangées. La conversion **`Double.parseDouble(corps)` a disparu** : la réponse gRPC est un message typé dont `getResultat()` est déjà un `double`, alors qu'au TP4 le résultat arrivait en texte (`text/plain`).

### D.5 : arrêt de l'instance 8083

![01-d-5-t-87-s-apres-l-arret-de-8083](captures/d5/01-d-5-t-87-s-apres-l-arret-de-8083.png)

![02-d-5-apres-relance-de-8083-45-s](captures/d5/02-d-5-apres-relance-de-8083-45-s.png)

![03-d-5-apres-relance-de-8083-45-s](captures/d5/03-d-5-apres-relance-de-8083-45-s.png)

![04-d-5-apres-relance-de-8083-45-s](captures/d5/04-d-5-apres-relance-de-8083-45-s.png)

**Remarque honnête.** Sans IntelliJ, je n'ai pas de bouton Stop : l'instance est arrêtée par `taskkill /F`, c'est-à-dire **brutalement**. Elle n'envoie donc pas sa désinscription (`DELETE /eureka/apps/...`), et l'annuaire ne la retire qu'à **l'expiration de son bail** (`lease-expiration-duration-in-seconds=10`, dans le dépôt) et au nettoyage suivant (`eviction-interval-timer-in-ms=5000`). Il faut ensuite que le cache de réponses du serveur Eureka (30 s par défaut) et la copie locale d'historique-service (5 s) se renouvellent. Dans l'exécution ci-dessus, juste après l'arrêt, une requête sur deux répond **503 `UNAVAILABLE`**, comme le prévoit l'énoncé. **À t = 42 s**, tout est en **201** sur 8081 seule. Lors d'une **première** exécution (même arrêt brutal), il restait encore des 503 à 40 s : la durée de la fenêtre dépend du moment où tombent le nettoyage et les renouvellements de cache. Après la relance de 8083, l'alternance 9093 / 9091 reprend, et le canal existant vers `:9093` se reconnecte tout seul. Le canal est resté dans la `Map` pendant l'arrêt.

**Question D.4.** Deux améliorations :
1. **Réessayer sur une autre instance** quand le code est `UNAVAILABLE`. La boucle parcourt les instances restantes avant d'abandonner : l'utilisateur ne voit plus le 503 tant qu'une instance répond.
2. Activer le **contrôle de santé côté client** (`spring.grpc.client.channels.<nom>.health.enabled=true`, service `grpc.health.v1.Health`, présent sur le serveur grâce à `grpc-services`). On écarte du tour de rôle les instances dont le canal n'est pas `READY`, par exemple avec `canal.getState(false)` ou un *load balancer* gRPC `round_robin` alimenté par un *name resolver* branché sur `DiscoveryClient`.

Au TP4, Spring Cloud LoadBalancer était dans la **même** situation : il choisissait encore l'instance arrêtée tant que sa copie de l'annuaire la contenait, et Feign renvoyait une erreur de connexion (503). Il fallait activer `spring.cloud.loadbalancer.retry` ou un *health-check* pour l'éviter.

## Partie E : à travers la passerelle et le dépôt de configuration

### E.1 : rien n'a changé pour le client

![01-e-1-a-travers-la-passerelle-8888-201](captures/e1/01-e-1-a-travers-la-passerelle-8888-201.png)

![02-e-1-a-travers-la-passerelle-8888-200](captures/e1/02-e-1-a-travers-la-passerelle-8888-200.png)

![03-e-1-a-travers-la-passerelle-8888-200](captures/e1/03-e-1-a-travers-la-passerelle-8888-200.png)

![04-e-1-a-travers-la-passerelle-8888](captures/e1/04-e-1-a-travers-la-passerelle-8888.png)

![05-e-1-a-travers-la-passerelle-8888](captures/e1/05-e-1-a-travers-la-passerelle-8888.png)

![06-e-1-a-travers-la-passerelle-8888](captures/e1/06-e-1-a-travers-la-passerelle-8888.png)

![07-e-1-a-travers-la-passerelle-8888](captures/e1/07-e-1-a-travers-la-passerelle-8888.png)

La requête 1 est traversée par la passerelle, puis historique-service, puis gRPC jusqu'à calcul-service 8083 (`gRPC soustraction 10,4`). La requête 2 reste un appel REST sur 8081 (`somme 2+3`, sans « gRPC »). L'API REST du TP3 est intacte, et aucune route de la passerelle ne mentionne 9091 ou 9093.

**Remarque.** Au moment de la capture, la liste des routes ne contenait que trois services (CALCUL, HISTORIQUE, CONFIG). La passerelle, lancée 15 s plus tôt, ne voyait pas encore sa **propre** inscription dans sa copie de l'annuaire : la route `GATEWAY-SERVICE` arrive au renouvellement suivant, comme au TP4.

**Question E.1.** Ce n'est **pas** possible avec ce TP. La passerelle route du HTTP/1.1 vers des URI `lb://` en HTTP/REST, et calcul-service ne publie dans l'annuaire que son port HTTP (le port gRPC est dans une métadonnée que la passerelle ignore). Deux solutions :
- **gRPC-Web** : le navigateur parle un gRPC adapté à HTTP/1.1. Un proxy (**Envoy** avec le filtre `grpc_web`, ou `grpcwebproxy`) le traduit en gRPC HTTP/2 vers le serveur.
- Pour un client gRPC natif, un proxy **compatible HTTP/2 de bout en bout** (Envoy, ou Spring Cloud Gateway avec HTTP/2 et TLS activés, `server.http2.enabled=true`) avec une route vers `hôte:909x`.

Dans les deux cas, il faut exposer explicitement le port gRPC derrière ce proxy.

### E.2 : limite 500 dans le dépôt, refresh de la seule instance 8081

![01-e-2-commit-refresh-de-8081-seulement](captures/e2/01-e-2-commit-refresh-de-8081-seulement.png)

![02-e-2-commit-refresh-de-8081-seulement](captures/e2/02-e-2-commit-refresh-de-8081-seulement.png)

![03-e-2-commit-refresh-de-8081-seulement](captures/e2/03-e-2-commit-refresh-de-8081-seulement.png)

![04-e-2-requete-4-refresh-de-8083-puis-quatre-envois](captures/e2/04-e-2-requete-4-refresh-de-8083-puis-quatre-envois.png)

![05-e-2-remise-a-2000](captures/e2/05-e-2-remise-a-2000.png)

![06-e-2-remise-a-2000](captures/e2/06-e-2-remise-a-2000.png)

| N° | Requête | Résultat obtenu |
|---|---|---|
| 1 | gRPC `localhost:9091` somme 600+1 | **3 INVALID_ARGUMENT** `Erreur : operande hors limite (max 500)` : nouvelle limite appliquée sans redémarrage |
| 2 | gRPC `localhost:9093` même message | **0 OK** `resultat 601`, port 8083 : instance non rafraîchie (2000) |
| 3 | `POST :8082/operations` somme 600+1, ×4 | **400 / 201 / 400 / 201** : une instance sur deux applique la nouvelle limite |
| 4 | refresh de 8083, puis requête 3 ×4 | **400 ×4** : les deux instances sont cohérentes |

La limite a ensuite été remise à 2000 (commit) et les deux instances rafraîchies.

**Question E.2.** Le `@Value` d'un bean `@RefreshScope` est lu **à la création du bean**, c'est-à-dire au premier appel après chaque refresh. Le bean est alors recréé, et toutes les valeurs sont relues une fois. `env.getProperty(...)` lit la valeur **à chaque appel**. Seule cette seconde approche fonctionne pour un bean qui **ne doit pas être enveloppé dans un proxy**, comme le `BindableService` enregistré par Spring gRPC. *Inconvénient* : chaque lecture parcourt la chaîne des `PropertySource` et convertit la chaîne en `Integer`. Pour une propriété lue des milliers de fois par seconde, ce coût devient sensible. On préfère alors un bean `@ConfigurationProperties` (re-lié au refresh, simple lecture d'un champ) ou une valeur mise en cache et invalidée par un écouteur `EnvironmentChangeEvent`.

**Question E.3.**

| Façon | Client | Contrat | Adresse connue par… |
|---|---|---|---|
| REST direct (TP3) | un humain (Swagger UI), la passerelle | OpenAPI généré (`/v3/api-docs`), implicite côté code | URL saisie, ou route `lb://` de la passerelle (Eureka) |
| REST via OpenFeign (TP4, remplacé) | historique-service | annotations `@FeignClient` / `@GetMapping`, non vérifiées | LoadBalancer + Eureka (`name = "CALCUL-SERVICE"`) |
| gRPC (TP6) | historique-service | `calcul.proto`, vérifié à la compilation | `DiscoveryClient` + métadonnée `grpc.port` |

Je supprimerais **REST via OpenFeign**, ce qu'a fait ce TP : il fait double emploi avec gRPC pour l'appel interne, en moins sûr (pas de contrat compilé) et en moins efficace. Je garde le REST direct pour les clients **extérieurs** (navigateur, passerelle, Swagger), qui ne parlent pas gRPC.

## Questions de synthèse

**1. Tableau A.3 : où chaque différence a été observée**

| Aspect | Étape |
|---|---|
| Contrat explicite `calcul.proto` | B.1, B.3 (code généré), question B.1 |
| Format binaire Protobuf | C.5 (11/23 octets, réponse typée), D.3 (plus de `parseDouble`) |
| Transport HTTP/2, canal persistant | C.4 (9091 inaccessible en HTTP/1.1), question D.1 (2 canaux réutilisés) |
| Code client : stub généré + `CalculGrpcClient` | D.2 |
| Choix de l'instance écrit à la main | D.4, question D.1 (alternance), D.5 |
| Port gRPC publié dans Eureka | C.3, C.4 (`/eureka/apps/CALCUL-SERVICE`), question D.2 |
| Erreurs `StatusRuntimeException` | C.5 (4-6), D.4 (4, 6), D.5 (503 UNAVAILABLE) |
| Erreurs côté service : `GrpcExceptionHandler` | C.2, C.5 (`INVALID_ARGUMENT`) |
| Test direct : client gRPC par réflexion | C.5 |
| Dépendances Maven | B.2, D.1 |
| Configuration : port local, métadonnée et limite dans le dépôt | C.3, E.2 |
| REST, passerelle et Swagger inchangés | C.4, E.1 |

**2. Trajet de `POST :8888/historique-service/operations` `{"operateur":"somme","a":1,"b":2}`**

```
Swagger UI --HTTP/1.1 POST JSON--> gateway-service :8888
   gateway : copie locale de l'annuaire, nom HISTORIQUE-SERVICE -> 192.168.x.x:8082 (LoadBalancer)
gateway --HTTP/1.1 POST /operations (prefixe retire, X-Forwarded-*)--> historique-service :8082
   OperationController.creer : limite HistoriqueParams (50) OK, operateur OK
   CalculGrpcClient : DiscoveryClient.getInstances("calcul-service")  (copie locale d'Eureka, nom CALCUL-SERVICE)
                      tour de role -> instance 8081 ; metadata grpc.port=9091 ; canal 192.168.x.x:9091 (reutilise)
historique --HTTP/2 gRPC calcul.Calcul/Calculer, CalculRequest{somme,1,2} (Protobuf, ~11 octets)--> calcul-service :9091
   CalculGrpcService.calculer : verifierLimite (Environment, 2000), Calculatrice.somme(1,2)
   trace "[calcul-service:8081] gRPC somme 1,2"
calcul --CalculReponse{somme,1,2,3.0,8081} + statut 0 OK (trailers HTTP/2)--> historique
   OperationService.ajouter -> id n
historique --HTTP/1.1 201 Created, Location .../operations/n, JSON--> gateway --201 (Location :8888)--> Swagger UI
```

Deux consultations de l'annuaire : la **passerelle** (HISTORIQUE-SERVICE) et **historique-service** (CALCUL-SERVICE). Toutes deux lisent leur copie locale, sans requête à Eureka au moment de l'appel.

**3. Trois erreurs du TP4 devenues des erreurs de compilation.**
1. Une faute dans le nom de la méthode ou de l'URI (`/calcul/{operateur}` contre `/calcul/{operatuer}`) : en gRPC, `calculer` n'existe que si le `.proto` la déclare, sinon `cannot find symbol`.
2. Un nom de paramètre différent (`@RequestParam("a")` contre `"x"`) : en gRPC, `setA(...)` / `getA()` sont générés, et `setX` ne compile pas.
3. Un mauvais type de réponse (lire `"3.5"` en `int`, oublier `parseDouble`) : en gRPC, `getResultat()` est un `double` typé, et l'affecter à un `String` ne compile pas.

**4. Mon tour de rôle contre LoadBalancer.** *Il fait* : la liste des instances (copie locale d'Eureka, rafraîchie toutes les 5 s), le tour de rôle `AtomicInteger` sûr entre threads et la réutilisation d'un canal par instance. *Il ne fait pas* : de cache propre avec TTL (il interroge `DiscoveryClient` à chaque appel), de contrôle de **santé** des instances, de **réessai** sur une autre instance (vu en D.5), de **statistiques** ni de stratégies alternatives (*weighted*, *zone preference*, *same instance*), et il ne retire jamais un canal mort de la `Map`.

**5. La métadonnée `grpc.port`.** Eureka ne connaît qu'un port, le port HTTP. La métadonnée transporte une seconde information, libre (clé/valeur), que l'annuaire stocke et redistribue telle quelle : le port gRPC de **cette** instance. Si deux instances sur la même machine avaient le **même** port gRPC, la seconde ne démarrerait pas (`Address already in use`, port Netty déjà pris). Et si elle publiait quand même ce port sans l'ouvrir, tous les appels qui lui sont destinés iraient en fait à la première instance : la répartition serait faussée.

**6. Classement.** `spring.grpc.server.port` reste **local** : il est propre à chaque instance (9091, puis 9093 en ligne de commande), comme `server.port`. `eureka.instance.metadata-map.grpc.port=${spring.grpc.server.port}` va dans le **dépôt**, car la ligne est identique pour toutes les instances et chacune résout `${...}` chez elle. **Oui**, `calcul.max-operande` agit sur gRPC **sans redémarrage** (E.2, appel 1). `CalculGrpcService` la relit dans l'`Environment` à chaque appel, et `POST /actuator/refresh` met cet `Environment` à jour.

**7. Ajouter `puissance`.** Dans l'ordre :
1. `Calculatrice.java` : méthode `puissance(a, b)` ;
2. `CalculController.java` : `@GetMapping("/calcul/puissance")` (REST) ;
3. `CalculGrpcService.java` : `case "puissance"` dans le `switch` ;
4. `OperationController.java` (historique-service) : `"puissance"` dans `OPERATEURS`.

Le `.proto` n'a **pas** besoin de changer, puisque l'opérateur est une `string`. Si l'on ajoutait une méthode `rpc Puissance`, on modifierait aussi les **deux** `calcul.proto`. Les fichiers **générés** sont alors `CalculGrpc.java`, `CalculRequest*.java`, `CalculReponse*.java` et `CalculProto.java` (dans `target/`, recréés par `mvn compile`). On ne les écrit jamais.

**8. REST ou gRPC.** On garde **REST/JSON** :
- pour une API **publique** consommée par des navigateurs ou des partenaires, sans HTTP/2 de bout en bout ni génération de code ;
- quand la **lisibilité et le débogage** priment (curl, Swagger, cache HTTP, faible volume).

**gRPC** s'impose :
- pour des appels **internes fréquents** entre services, où la latence et la taille comptent ;
- pour le **streaming** (flux serveur, client ou bidirectionnel) et les contrats **multi-langages** générés.

Dans la calculatrice, la frontière est la **passerelle** : REST vers l'extérieur (Swagger, passerelle, API REST de calcul-service), gRPC à l'intérieur (historique → calcul).

**9.** Côté serveur : **`CalculGrpc.CalculImplBase`**, étendue par `CalculGrpcService`. Côté client : **`CalculGrpc.CalculBlockingStub`**, obtenu par `CalculGrpc.newBlockingStub(canal)`. Ces deux classes internes viennent du **même fichier généré** `CalculGrpc.java`, produit par `protoc-gen-grpc-java` à partir du même `calcul.proto` dans chaque module.

**10. Construire et lancer sans IntelliJ**

```bash
cd calculatrice-spring-cloud
mvn clean package -DskipTests          # 5 modules ; protoc lance dans calcul-service et historique-service

java -jar eureka-service/target/eureka-service-0.0.1-SNAPSHOT.jar
java -jar config-service/target/config-service-0.0.1-SNAPSHOT.jar \
     --spring.cloud.config.server.git.uri=file:///CHEMIN/calculatrice-config-repo
java -jar calcul-service/target/calcul-service-0.0.1-SNAPSHOT.jar                     # 8081 + gRPC 9091
java -jar calcul-service/target/calcul-service-0.0.1-SNAPSHOT.jar --server.port=8083 --spring.grpc.server.port=9093
java -jar historique-service/target/historique-service-0.0.1-SNAPSHOT.jar
java -jar gateway-service/target/gateway-service-0.0.1-SNAPSHOT.jar
```

Les six consoles (lignes `Tomcat started on port 808x` et `gRPC Server started, listening on … :909x` pour les deux instances) :

![01-eureka-service-8761](captures/consoles/01-eureka-service-8761.png)

![02-config-service-9999](captures/consoles/02-config-service-9999.png)

![03-calcul-service-8081-9091](captures/consoles/03-calcul-service-8081-9091.png)

![04-calcul-service-8083-9093](captures/consoles/04-calcul-service-8083-9093.png)

![05-historique-service-8082](captures/consoles/05-historique-service-8082.png)

![06-gateway-service-8888](captures/consoles/06-gateway-service-8888.png)

**11. Sécurité du serveur gRPC.**

| Point | Risque | Correction |
|---|---|---|
| Pas de TLS | messages lisibles et modifiables sur le réseau (écoute, *man in the middle*) | TLS par les **SSL bundles** de Spring Boot (`spring.grpc.server.ssl.bundle=...`, `spring.ssl.bundle.jks.*`), mTLS entre services |
| Pas d'authentification | n'importe quelle machine du réseau peut appeler `Calculer` en contournant la passerelle et les règles de historique-service | **Spring Security** pour gRPC (intercepteur d'authentification, jeton JWT / OAuth2 dans les métadonnées d'appel, `@PreAuthorize`) |
| Réflexion activée | description complète de l'API offerte à un attaquant | `spring.grpc.server.reflection.enabled=false` en production |

**12. Comparaison avec le trajet du TP4.** Les segments client → passerelle → historique-service sont **identiques** (HTTP/1.1, REST/JSON, routes dynamiques) : ce sont les seuls **visibles du client**. Le segment **historique-service → calcul-service** a changé : HTTP/1.1 `GET /calcul/somme?a=1&b=2`, réponse texte `3`, instance choisie par LoadBalancer, est devenu HTTP/2 gRPC `calcul.Calcul/Calculer` avec des messages Protobuf, une instance choisie par `CalculGrpcClient` et le port lu dans la métadonnée Eureka. Ce segment est interne et invisible du client, qui reçoit exactement la même réponse 201.
