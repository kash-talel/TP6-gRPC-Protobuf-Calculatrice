package outil;

import com.exemple.calcul.grpc.CalculGrpc;
import com.exemple.calcul.grpc.CalculReponse;
import com.exemple.calcul.grpc.CalculRequest;
import com.google.protobuf.DescriptorProtos.FileDescriptorProto;
import com.google.protobuf.util.JsonFormat;
import io.grpc.ManagedChannel;
import io.grpc.ManagedChannelBuilder;
import io.grpc.StatusRuntimeException;
import io.grpc.reflection.v1.ServerReflectionGrpc;
import io.grpc.reflection.v1.ServerReflectionRequest;
import io.grpc.reflection.v1.ServerReflectionResponse;
import io.grpc.stub.StreamObserver;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

/**
 * Client gRPC de test, equivalent en ligne de commande de Postman (mode gRPC) :
 *   list  hote:port          -> services et methodes obtenus par REFLEXION (sans le .proto)
 *   call  hote:port 'json'   -> appelle calcul.Calcul/Calculer, affiche statut, reponse, tailles
 */
public class GrpcClient {

    public static void main(String[] args) throws Exception {
        ManagedChannel canal = ManagedChannelBuilder.forTarget(args[1]).usePlaintext().build();
        try {
            if (args[0].equals("list")) lister(canal); else appeler(canal, args[2]);
        } finally {
            canal.shutdownNow().awaitTermination(2, TimeUnit.SECONDS);
        }
    }

    static List<ServerReflectionResponse> reflexion(ManagedChannel canal, List<ServerReflectionRequest> reqs) throws Exception {
        List<ServerReflectionResponse> out = new ArrayList<>();
        CountDownLatch fin = new CountDownLatch(1);
        StreamObserver<ServerReflectionRequest> flux = ServerReflectionGrpc.newStub(canal)
                .serverReflectionInfo(new StreamObserver<>() {
                    public void onNext(ServerReflectionResponse r) { out.add(r); }
                    public void onError(Throwable t) { t.printStackTrace(); fin.countDown(); }
                    public void onCompleted() { fin.countDown(); }
                });
        reqs.forEach(flux::onNext);
        flux.onCompleted();
        fin.await(10, TimeUnit.SECONDS);
        return out;
    }

    static void lister(ManagedChannel canal) throws Exception {
        var services = reflexion(canal, List.of(ServerReflectionRequest.newBuilder().setListServices("").build()))
                .get(0).getListServicesResponse().getServiceList();
        System.out.println("Services publies par reflexion (grpc.reflection.v1) :");
        for (var s : services) {
            System.out.println("  " + s.getName());
            var rep = reflexion(canal, List.of(ServerReflectionRequest.newBuilder().setFileContainingSymbol(s.getName()).build())).get(0);
            for (var bytes : rep.getFileDescriptorResponse().getFileDescriptorProtoList()) {
                FileDescriptorProto f = FileDescriptorProto.parseFrom(bytes);
                f.getServiceList().stream().filter(sv -> (f.getPackage() + "." + sv.getName()).equals(s.getName()))
                        .forEach(sv -> sv.getMethodList().forEach(m -> System.out.println("      rpc " + m.getName()
                                + " (" + m.getInputType().substring(1) + ") returns ("
                                + (m.getServerStreaming() ? "stream " : "") + m.getOutputType().substring(1) + ")")));
                if (s.getName().equals("calcul.Calcul")) {
                    f.getMessageTypeList().forEach(msg -> System.out.println("      message " + msg.getName() + " { "
                            + String.join("; ", msg.getFieldList().stream().map(fd -> fd.getType().name().substring(5).toLowerCase()
                            + " " + fd.getName() + " = " + fd.getNumber()).toList()) + " }"));
                }
            }
        }
    }

    static void appeler(ManagedChannel canal, String json) throws Exception {
        CalculRequest.Builder b = CalculRequest.newBuilder();
        JsonFormat.parser().merge(json, b);
        CalculRequest req = b.build();
        System.out.println("Methode : calcul.Calcul/Calculer   message envoye : " + json
                + "   (" + req.getSerializedSize() + " octets Protobuf)");
        long t = System.nanoTime();
        try {
            CalculReponse rep = CalculGrpc.newBlockingStub(canal).withDeadlineAfter(10, TimeUnit.SECONDS).calculer(req);
            System.out.printf("Statut : 0 OK   (%d ms)%n", (System.nanoTime() - t) / 1_000_000);
            System.out.println("Reponse (" + rep.getSerializedSize() + " octets Protobuf) : "
                    + JsonFormat.printer().omittingInsignificantWhitespace().print(rep));
        } catch (StatusRuntimeException e) {
            System.out.printf("Statut : %d %s   (%d ms)%n", e.getStatus().getCode().value(), e.getStatus().getCode(),
                    (System.nanoTime() - t) / 1_000_000);
            System.out.println("Detail : " + e.getStatus().getDescription());
        }
    }
}
