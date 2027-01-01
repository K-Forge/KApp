# Kubernetes en KApp: guía para entenderlo y sustentarlo

Cómo levantarlo está en [`deploy/k8s/README.md`](../deploy/k8s/README.md). Esto explica qué es cada pieza.

## La idea en una frase

Con Docker Compose usted dice **qué contenedores arrancar**. Con Kubernetes usted declara **cómo debe estar
el sistema** (por ejemplo, «una copia de map-service, que responda») y Kubernetes trabaja todo el tiempo para
que la realidad coincida con eso.

## Las piezas, con KApp de ejemplo

| Pieza | Qué es | En KApp |
|---|---|---|
| Clúster y nodo | Las máquinas que Kubernetes administra | Un nodo, que `kind` simula dentro de un contenedor |
| Pod | Uno o varios contenedores que viven y mueren juntos | Cada copia de un servicio |
| Deployment | Cuántas copias de un pod debe haber y con qué imagen | `base/map-service.yaml` |
| StatefulSet | Lo mismo, para algo con datos: conserva nombre y disco | `mongo-0` |
| Service | Un nombre y una dirección estables delante de los pods | `http://map-service:8085`, igual que en Compose |
| ConfigMap y Secret | Configuración fuera de la imagen; el Secret es lo sensible | `kapp-config`, `kapp-secrets` |
| NodePort | Abre un Service hacia fuera del clúster | Solo el gateway, el portal y el login de prueba |
| Namespace | Una carpeta para agrupar objetos | `kapp` |
| Kustomize | Una base común más las diferencias de cada ambiente | `base/` y `local/` |

No hay Eureka: el DNS de Kubernetes resuelve el nombre de cada Service, que es lo que Eureka hacía.

## Las tres sondas (preguntan seguro en una sustentación)

Kubernetes le pregunta a cada servicio cómo está, usando Spring Boot Actuator:

- **startup**: «¿ya terminó de arrancar?». Mientras no, no lo reinicia. Una JVM tarda.
- **liveness**: «¿sigue vivo?». Si deja de responder, lo reinicia.
- **readiness**: «¿puede atender?». Si no, deja de enviarle peticiones sin reiniciarlo.

## Laboratorio (unos 20 minutos)

```bash
scripts/k8s-up.sh
kubectl get pods -n kapp                                   # todo lo que está corriendo

# 1. Autorrecuperación: borre un pod y mire cómo nace otro
kubectl delete pod -n kapp -l app.kubernetes.io/name=map-service
kubectl get pods -n kapp -w                                # Ctrl+C para salir

# 2. Escalar: dos copias del mapa detrás del mismo nombre
kubectl scale -n kapp deploy/map-service --replicas=2

# 3. Ver qué pasa por dentro
kubectl logs -n kapp deploy/auth-service
kubectl describe pod -n kapp mongo-0                       # al final, los eventos

# 4. Lo que de verdad se va a aplicar, ya armado por Kustomize
kubectl kustomize deploy/k8s/local

scripts/k8s-down.sh
```

Con una sola copia, borrar el pod deja el mapa caído mientras arranca el nuevo. La autorrecuperación no es
lo mismo que alta disponibilidad: para esa se necesitan dos copias o más, y más de un nodo.

## Seguridad que ya trae

Los servicios Java corren sin root, con el disco de solo lectura (menos `/tmp`), sin capacidades de Linux y
sin credencial para hablar con la API de Kubernetes. Solo el gateway se publica: los demás no se alcanzan
desde fuera. Cada servicio tiene su propia cuenta de MongoDB y solo abre su base.

Un Secret de Kubernetes **no está cifrado**, solo codificado en base64. Sirve para no escribir claves en los
archivos; para producción hay que cifrar etcd o usar SOPS u otro gestor.

## Preguntas que le pueden hacer

- **¿Por qué Kubernetes y no Compose?** Reinicia lo que falla, actualiza sin cortar (con dos copias), escala un
  servicio solo y el mismo manifiesto sirve en cualquier servidor. El costo: más memoria y más que aprender.
  Para un solo servidor pequeño, Compose es suficiente, y hay que decirlo.
- **¿Por qué kind?** Corre Kubernetes real en un computador, sin pagar nube.
- **¿Qué falta para producción?** El servidor que decida TI, TLS, Ingress con el borde público, NetworkPolicy,
  copias de seguridad de MongoDB, dos o más nodos y secretos cifrados.

## Para estudiar

1. Los [conceptos básicos](https://kubernetes.io/es/docs/concepts/) en la documentación oficial, en español.
2. El laboratorio de arriba, dos veces, leyendo cada manifiesto.
3. Las pruebas con JUnit de `app/backend/e2e`: son la evidencia de que lo desplegado funciona.
