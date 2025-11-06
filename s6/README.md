# M2 IR - S6 : Scalabilité & Résilience

Ce dossier contient les livrables pour la session S6, axée sur la scalabilité automatique (HPA) et la résilience (PDB) de notre service API.

## 1. Manifestes Kubernetes

Les manifestes suivants ont été créés pour répondre aux objectifs du S6 :

* `01-api-deployment-resources.yaml`: Mise à jour du Deployment `api` (du S4) pour inclure les **requests** et **limits** de ressources (CPU/Mémoire). [cite_start]C'est une étape obligatoire pour que le HPA puisse calculer l'utilisation CPU [cite: 217-221].
* `02-api-hpa.yaml`: Crée l'objet `HorizontalPodAutoscaler` (HPA). [cite_start]Il est configuré pour surveiller l'utilisation du CPU du Deployment `api` et maintenir une moyenne de 60% [cite: 223-239]. [cite_start]Le nombre de pods doit rester entre 2 (min) et 6 (max) [cite: 230-232].
* `03-api-pdb.yaml`: Crée l'objet `PodDisruptionBudget` (PDB). [cite_start]Il garantit qu'en cas d'opération de maintenance volontaire (ex: drainage d'un nœud), **2 replicas** de l'API resteront toujours disponibles [cite: 247-252].

*(Note : Le `metrics-server` a dû être installé et débogué dans le namespace `kube-system` pour que le HPA puisse récupérer les métriques CPU (`<unknown>` corrigé).)*

---

## 2. Fiche SLO/SLI

Avant de lancer le test de charge, les objectifs de niveau de service (SLO) suivants ont été définis pour notre service API.

| Service | SLI (Indicateur) | Cible (SLO) | Fenêtre | Méthode de mesure (Prometheus) |
| :--- | :--- | :--- | :--- | :--- |
| **API** | **Latence p95** | **< 300 ms** | 30j | `histogram_quantile(0.95, ...)` |
| **API** | **Taux d'erreur** | **< 1 %** | 30j | `rate(erreurs_5xx) / rate(total)` |
| **API** | **Disponibilité** | **≥ 99.5 %** | 30j | (Mesure des erreurs ou sondes) |
| **API** | **Saturation CPU** | **< 80 %** | 30j | `container_cpu_usage_seconds_total` |

---

## 3. Scénario de Test de Charge (k6)

Pour valider le HPA, un test de charge a été effectué avec `k6`.

### Scénario

Le test `k6` a été configuré pour générer une charge constante de **70 requêtes par seconde** sur l'endpoint `/uuid` de l'API (endpoint qui consomme du CPU).

En raison d'un problème persistant de 404 sur l'Ingress (S4), le test a été exécuté en **contournant l'Ingress** et en utilisant `kubectl port-forward` pour cibler directement un pod `api`.

### Script k6 (`load-test.js`)

```javascript
import http from 'k6/http';
import { check } from 'k6';

export const options = {
  scenarios: {
    rps: {
      executor: 'constant-arrival-rate',
      rate: 70, // 70 requêtes/sec
      timeUnit: '1s',
      duration: '5m',
      preAllocatedVUs: 20,
      maxVUs: 50,
    },
  },
};

export default () => {
  // On vise le port-forward local, pas l'Ingress
  const res = http.get('http://localhost:8080/uuid'); 
  check(res, { 'status 200': r => r.status === 200 });
};

# REX S6 : Scalabilité & HPA

## Objectif
L'objectif était de rendre notre `api` (du S4) scalable. [cite_start]Cela impliquait d'ajouter des `resources` (requests/limits) au pod [cite: 198, 206, 217-221][cite_start], de créer un `HorizontalPodAutoscaler` (HPA) [cite: 199, 223-225] [cite_start]pour surveiller le CPU, et de valider le scaling avec un test de charge `k6` [cite: 9, 276-288].

##  Problèmes Rencontrés & Résolution

Ce TP a été le plus complexe à déboguer.

1.  **Problème n°1 : HPA `unknown`**
    * L'HPA affichait `cpu: <unknown>/60%`.
    * **Cause Racine :** Le `metrics-server` (dans `kube-system`) était en `CrashLoopBackOff`.
    * **Résolution :** Nous avons dû déboguer le `metrics-server` en inspectant ses logs (`kubectl logs -n kube-system... --previous`). Le problème était sa `livenessProbe` (sonde de vitalité) qui échouait avant même que le pod ait fini de démarrer. La solution a été d'appliquer un patch au manifeste du `metrics-server` pour ajouter un `initialDelaySeconds: 20` à sa sonde.

2.  **Problème n°2 : Le test de charge `k6` échouait ou ne faisait rien**
    * [cite_start]*Tentative A :* Le script `k6` [cite: 276-288] (utilisant `/delay/1`) n'a généré aucune charge CPU (car "attendre" n'est pas "calculer").
    * *Tentative B :* Le `k6` visant `https://workshop.local/api/uuid` échouait à 100% (à cause du problème du S4).
    * **Résolution :** Nous avons adopté une stratégie de contournement (bypass).
        1.  Le script `k6` a été modifié pour viser `http://localhost:8080/uuid`.
        2.  Un `kubectl port-forward` a été lancé pour créer un tunnel direct vers un pod `api`.
        3.  Le test de charge a été lancé via ce tunnel, en contournant l'Ingress S4 défectueux.

3.  **Résultat Final :** Le test de charge a fonctionné. Le HPA a vu le CPU du pod `api` dépasser 130% et a immédiatement réagi, faisant passer le nombre de `REPLICAS` de 2 à 5.

##  Leçons Apprises

* **Leçon n°1 :** Le HPA est inutile sans un `metrics-server` sain.
* **Leçon n°2 :** `port-forward` n'est pas seulement pour le débogage, c'est un outil essentiel pour les tests de charge en isolation (pour tester le HPA sans dépendre de l'Ingress).
* **Leçon n°3 :** Les sondes (`livenessProbe`) doivent être configurées avec un `initialDelaySeconds` suffisant pour les applications qui mettent du temps à démarrer.

---