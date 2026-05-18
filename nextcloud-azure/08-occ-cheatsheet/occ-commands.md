# Cheatsheet — Commandes `occ` Nextcloud 28

> Toutes les commandes `occ` doivent être exécutées en tant que `www-data` :
> ```bash
> sudo -u www-data php /var/www/nextcloud/occ <commande>
> ```
> Alias recommandé : `alias occ='sudo -u www-data php /var/www/nextcloud/occ'`

---

## Maintenance

| Commande | Description |
|---|---|
| `occ maintenance:mode --on` | Activer le mode maintenance (bloque les connexions) |
| `occ maintenance:mode --off` | Désactiver le mode maintenance |
| `occ maintenance:repair` | Réparer l'installation (corriger les incohérences) |
| `occ maintenance:repair --include-expensive` | Réparation complète (plus lente) |
| `occ upgrade` | Lancer la mise à jour Nextcloud après remplacement des fichiers |
| `occ status` | Afficher la version et l'état de l'installation |
| `occ check` | Vérifier l'état des composants (DB, cache, etc.) |

---

## Utilisateurs

| Commande | Description |
|---|---|
| `occ user:list` | Lister tous les utilisateurs |
| `occ user:add <user> --display-name="Nom" --group="groupe"` | Créer un utilisateur |
| `occ user:delete <user>` | Supprimer un utilisateur |
| `occ user:resetpassword <user>` | Réinitialiser le mot de passe (interactif) |
| `OC_PASS="pass" occ user:add --password-from-env <user>` | Créer sans prompt |
| `occ user:setting <user> files quota "10 GB"` | Définir le quota de stockage |
| `occ user:setting <user> files quota none` | Quota illimité |
| `occ user:enable <user>` | Activer un compte |
| `occ user:disable <user>` | Désactiver un compte |
| `occ user:info <user>` | Informations détaillées sur un utilisateur |
| `occ user:report` | Rapport statistique sur les utilisateurs |

---

## Groupes

| Commande | Description |
|---|---|
| `occ group:list` | Lister tous les groupes |
| `occ group:add <groupe>` | Créer un groupe |
| `occ group:delete <groupe>` | Supprimer un groupe |
| `occ group:adduser <groupe> <user>` | Ajouter un utilisateur à un groupe |
| `occ group:removeuser <groupe> <user>` | Retirer un utilisateur d'un groupe |
| `occ group:info <groupe>` | Membres et informations d'un groupe |

---

## Applications

| Commande | Description |
|---|---|
| `occ app:list` | Lister toutes les apps (activées et désactivées) |
| `occ app:list --enabled` | Lister uniquement les apps activées |
| `occ app:enable <app>` | Activer une application |
| `occ app:disable <app>` | Désactiver une application |
| `occ app:install <app>` | Installer une application depuis l'App Store |
| `occ app:remove <app>` | Désinstaller une application |
| `occ app:update <app>` | Mettre à jour une application |
| `occ app:update --all` | Mettre à jour toutes les applications |

---

## Configuration système

| Commande | Description |
|---|---|
| `occ config:system:get <clé>` | Lire une valeur de config.php |
| `occ config:system:set <clé> --value="valeur"` | Écrire dans config.php |
| `occ config:system:delete <clé>` | Supprimer une clé de config.php |
| `occ config:list` | Afficher toute la configuration |
| `occ config:app:get <app> <clé>` | Lire la config d'une app |
| `occ config:app:set <app> <clé> --value="val"` | Écrire la config d'une app |

**Exemples fréquents :**
```bash
# Ajouter un domaine de confiance
occ config:system:set trusted_domains 2 --value="mon-domaine.fr"

# Configurer Redis
occ config:system:set memcache.local --value='\OC\Memcache\APCu'
occ config:system:set memcache.locking --value='\OC\Memcache\Redis'
occ config:system:set redis host --value="/var/run/redis/redis-server.sock"
occ config:system:set redis port --value="0" --type=integer

# Changer le niveau de log (0=DEBUG à 4=FATAL)
occ config:system:set loglevel --value="2" --type=integer
```

---

## Fichiers

| Commande | Description |
|---|---|
| `occ files:scan --all` | Scanner tous les fichiers (détecter nouveaux/supprimés) |
| `occ files:scan <user>` | Scanner les fichiers d'un utilisateur |
| `occ files:cleanup` | Nettoyer les entrées orphelines en base |
| `occ files:transfer-ownership <source> <dest>` | Transférer les fichiers entre utilisateurs |
| `occ files:remote-storage-check-availability` | Vérifier les stockages distants |
| `occ trashbin:cleanup --all-users` | Vider la corbeille de tous les utilisateurs |
| `occ versions:cleanup` | Nettoyer les versions de fichiers anciennes |

---

## Tâches de fond

| Commande | Description |
|---|---|
| `occ background:cron` | Utiliser le cron système comme planificateur |
| `occ background:ajax` | Utiliser Ajax comme planificateur |
| `occ background:webcron` | Utiliser Webcron comme planificateur |
| `occ background-job:list` | Lister les tâches planifiées |
| `occ background-job:execute <id>` | Exécuter manuellement une tâche |

---

## Chiffrement

| Commande | Description |
|---|---|
| `occ encryption:status` | Vérifier si le chiffrement est activé |
| `occ encryption:enable` | Activer le chiffrement côté serveur |
| `occ encryption:disable` | Désactiver le chiffrement |
| `occ encryption:encrypt-all` | Chiffrer tous les fichiers existants |
| `occ encryption:decrypt-all` | Déchiffrer tous les fichiers |
| `occ encryption:list-modules` | Lister les modules de chiffrement disponibles |

---

## 2FA et Sécurité

| Commande | Description |
|---|---|
| `occ twofactorauth:state <user>` | Vérifier l'état 2FA d'un utilisateur |
| `occ twofactorauth:enable <user> --all` | Activer la 2FA pour un utilisateur |
| `occ twofactorauth:disable <user> --all` | Désactiver la 2FA (en cas de perte d'appareil) |
| `occ bruteforce:reset <ip>` | Réinitialiser le ban brute-force pour une IP |

---

## Partages

| Commande | Description |
|---|---|
| `occ sharing:cleanup-remote-storages` | Nettoyer les partages distants |
| `occ share:list` | Lister tous les partages actifs |

---

## Diagnostic

```bash
# Vérification complète de santé
occ check

# Rapport des erreurs système
occ log:tail

# Informations de la base de données
occ db:status

# Convertir les colonnes BIGINT (migration NC 22+)
occ db:convert-filecache-bigint

# Ajouter les index manquants
occ db:add-missing-indices

# Ajouter les colonnes manquantes
occ db:add-missing-columns
```

---

## Flux de travail post-mise à jour

```bash
# 1. Activer la maintenance
occ maintenance:mode --on

# 2. Remplacer les fichiers (hors data/ et config/)

# 3. Lancer la mise à jour
occ upgrade

# 4. Ajouter les index/colonnes manquants
occ db:add-missing-indices
occ db:add-missing-columns
occ db:convert-filecache-bigint

# 5. Réparer
occ maintenance:repair

# 6. Désactiver la maintenance
occ maintenance:mode --off
```
