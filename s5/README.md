# M2 IR - S5 : Persistance & Workloads avec état

Ce dossier contient les livrables pour la session S5, axée sur le déploiement d'une base de données PostgreSQL persistante avec un StatefulSet.

## 1. Manifestes Kubernetes

Les manifestes suivants sont utilisés pour déployer l'application :

* `01-pg-secret.yaml`: Crée le Secret contenant les identifiants de la base de données.
* `02-pg-headless-service.yaml`: Crée le Service "Headless" requis par le StatefulSet pour une identité réseau stable.
* `03-pg-statefulset.yaml`: Déploie PostgreSQL en tant que StatefulSet, incluant le `volumeClaimTemplates` pour la création automatique d'un Persistent Volume Claim (PVC) dynamique.

## 2. Runbook de Backup / Restore

Procédure pour effectuer une sauvegarde logique (dump) et une restauration de la base de données.

### Pré-requis

Assurez-vous d'être dans le bon namespace (`workshop`) et que le pod `postgres-0` est en cours d'exécution.

### A. Commande de Backup

Cette commande exécute `pg_dumpall` à l'intérieur du pod et sauvegarde le contenu dans un fichier `backup.sql` local.

```bash
# Récupérer le nom du pod
$POD=$(kubectl -n workshop get po -l app=postgres -o jsonpath='{.items[0].metadata.name}')

# Exécuter la sauvegarde
echo "Sauvegarde de $POD..."
kubectl -n workshop exec -it "$POD" -- bash -c 'pg_dumpall -U postgres' > backup.sql

# REX S5 : Persistance & StatefulSet

## Objectif
[cite_start]L'objectif était de déployer une base de données PostgreSQL non pas comme un `Deployment`, mais comme un `StatefulSet` [cite: 135] [cite_start]pour garantir une identité stable (`postgres-0`) et un stockage persistant (via `volumeClaimTemplates` [cite: 142, 176]). [cite_start]L'objectif final était de valider un runbook de `backup/restore`[cite: 136, 181].

## Problèmes Rencontrés & Résolution

1.  **Problème YAML :** La première application (`kubectl apply -f .`) a échoué à cause d'erreurs `did not find expected key`.
2.  **Résolution :** C'était un simple problème d'indentation YAML (espaces vs. tabulations). [cite_start]Les fichiers ont été corrigés en copiant-collant les versions propres des manifestes [cite: 145-180].
3.  **Problème de Test :** Une fois le pod `postgres-0` en `Running` et le PVC en `Bound`, nous avons validé le runbook.
4.  **Résolution :** Nous avons simulé un désastre en créant une table (`CREATE TABLE...`), en la sauvegardant (`pg_dumpall`), en la supprimant (`DROP TABLE...`), puis en la restaurant (`psql`). [cite_start]Le test a été un succès [cite: 182-190].

## Leçons Apprises

* YAML est extrêmement sensible à l'indentation.
* Un `StatefulSet` est obligatoire pour les applications comme les bases de données.
* [cite_start]Le `volumeClaimTemplates` [cite: 176] est la "magie" du StatefulSet : il crée automatiquement un PVC (une demande de disque) pour chaque pod, qui se rattache au même disque après un redémarrage.