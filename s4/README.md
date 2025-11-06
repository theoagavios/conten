# TP S4 — Ingress, TLS, Config & Secrets (KIND - Windows)

Ce dépôt contient un ensemble de manifests et un script pour déployer le TP S4
dans un cluster **kind** sous Windows (PowerShell). Domaine utilisé : **workshop.local**.

## Contenu
- `kind/kind-config.yaml` : configuration kind (expose 80/443 sur l'hôte)
- `manifests/` : manifests Kubernetes (Namespace, ConfigMap, Secret, Deployments, Services, ClusterIssuer, Ingress)
- `apply-all.ps1` : script PowerShell pour créer le cluster et déployer tout
- `diagram/flux-l7.mmd` : diagramme Mermaid du flux L7

## Prérequis (Windows natif)
- Docker Desktop (activé)
- kind (installez via choco or winget, ou depuis https://kind.sigs.k8s.io)
- kubectl (compatible avec la version de kind)
- helm (optionnel, non utilisé par le script mais utile)
- PowerShell exécuté en **mode administrateur** (nécessaire pour modifier `hosts` et ouvrir ports 80/443)

## Utilisation (rapide)
Ouvrir PowerShell en administrateur et exécuter :
```powershell
cd <chemin_vers_repo>	p-s4-ingress-tls
.pply-all.ps1
```

Le script va :
1. (Re)créer un cluster kind nommé `tp-s4`
2. Installer l'Ingress NGINX controller (manifest provider/kind)
3. Installer cert-manager (manifest officiel)
4. Appliquer les manifests du répertoire `manifests/`
5. Ajouter `127.0.0.1 workshop.local` dans le fichier `hosts` Windows
6. Afficher quelques commandes de test (curl)

## Tester
Depuis PowerShell (ou browser) :
- Front : https://workshop.local/front  (le navigateur montrera un avertissement car le certificat est auto-signé)
- API  : https://workshop.local/api/status/200

Pour curl sans vérifier le certificat :
```powershell
curl.exe -k https://workshop.local/front
curl.exe -k https://workshop.local/api/status/200
```

## Rollback express (démo)
Casser volontairement (image invalide) puis revenir :
```powershell
kubectl -n workshop set image deployment/front front=nginx:broken
kubectl -n workshop rollout status deploy/front
kubectl -n workshop rollout undo deploy/front
```

## Notes
- Le certificat est auto-signé (ClusterIssuer `selfsigned`). Les navigateurs ne feront pas confiance au certificat produit ; utilisez `curl -k` pour les tests ou installez un CA local si nécessaire.
- Si vous préférez WSL2, exécutez plutôt `apply-all.ps1` depuis une session WSL et adaptez les chemins.

# REX S4 : Ingress, Configuration & Secrets

##  Objectif
[cite_start]L'objectif était d'exposer deux services (`front` et `api`) derrière un seul nom de domaine Ingress (`https://workshop.local`), sécurisé par TLS (via cert-manager) [cite: 20, 21][cite_start], et d'injecter des configurations (ConfigMap/Secret)[cite: 21, 30].

##  Problèmes Rencontrés & Résolution

Le défi majeur de ce TP a été une erreur `404 Not Found` persistante sur **toutes** les routes (`/front` et `/api`).

1.  **Diagnostic Initial :** Le `404` sur `/api/uuid` a d'abord été pris pour un problème de `rewrite-target` sur l'Ingress.
2.  **Cause Racine :** Après de nombreuses vérifications (pods `api` fonctionnels, `port-forward` réussi), nous avons utilisé `kubectl describe pod -n workshop <front-pod>`.
3.  **La Découverte :** La cause racine était le pod `front`. [cite_start]Il était en `ImagePullBackOff` à cause d'une erreur `403 Forbidden` lors du téléchargement de l'image `ghcr.io/nginxdemos/hello:plain-text`[cite: 55].
4.  **Résolution :** L'image du `Deployment front` a été changée pour `nginx:alpine` (une image publique fiable).
5.  **Test Final :** Une fois les pods `front` et `api` en état `Running 1/1`, le pod NGINX Ingress Controller a (enfin) accepté la configuration de l'Ingress `web`, et les `curl -k https://...` ont fonctionné.

##  Leçons Apprises

* **Leçon n°1 :** L'Ingress NGINX est transactionnel. Si **une seule** route (`/front`) dans une configuration Ingress pointe vers un service "cassé" (un service sans Endpoints valides), NGINX peut **rejeter toute la configuration** pour ce domaine (`workshop.local`), ce qui provoque des 404 même sur les routes saines (`/api`).
* **Leçon n°2 :** Toujours utiliser `kubectl describe pod` pour trouver la cause d'un pod non-`Running`.
* **Leçon n°3 :** `port-forward` est l'outil ultime pour isoler un problème (tester le pod seul, sans le Service ni l'Ingress).