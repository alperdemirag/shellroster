# ShellRoster for Codex CLI

[English](README.md) · **Français** · [Español](README.es.md) · [简体中文](README.zh-CN.md) · [日本語](README.ja.md) · [Türkçe](README.tr.md)

**Choisissez un compte Codex par terminal.** Lancez `codex`, sélectionnez un profil enregistré avec les flèches et appuyez sur Entrée. Vous pouvez ouvrir un autre projet dans un deuxième onglet avec un compte différent. La session du premier onglet reste ouverte.

![Menu ShellRoster avec trois comptes fictifs, le quota hebdomadaire restant et les heures locales de renouvellement](assets/terminal.svg)

*Illustration avec des données fictives. Le menu est en anglais. ShellRoster est un projet indépendant conçu pour [OpenAI Codex CLI](https://developers.openai.com/codex/cli/).*

## Installation

Installez Codex CLI dans le terminal de votre choix. Vérifiez l’installation et la connexion avec `codex --version` puis `codex login status`. Si nécessaire, lancez `codex login` une fois avant d’installer ShellRoster. Téléchargez le dépôt au format ZIP, décompressez l’archive et ouvrez un terminal dans le dossier contenant ce README.

Avant d’utiliser le sélecteur sous macOS ou d’activer le partage sous Windows, vérifiez que `codex --help` propose `--no-daemon`.

### macOS · zsh

Examinez le script [ShellRoster.zsh](macos/ShellRoster.zsh), puis chargez-le dans une session zsh interactive.

```zsh
source ./macos/ShellRoster.zsh
codex
```

Le programme d’installation utilise le Perl fourni par macOS, place le menu dans `~/.codex-menu.zsh` et ajoute une ligne au fichier de démarrage de zsh. L’affichage expérimental de l’historique partagé dans `/resume` requiert Python 3.9 ou une version ultérieure.

### Windows · PowerShell

Utilisez Windows PowerShell 5.1 ou PowerShell 7 avec la version native de Codex CLI pour Windows. Examinez [ShellRoster.ps1](windows/ShellRoster.ps1). Si Windows bloque le fichier après vérification, exécutez `Unblock-File -LiteralPath .\windows\ShellRoster.ps1` uniquement pour ce fichier.

```powershell
& .\windows\ShellRoster.ps1 -Mode Check
& .\windows\ShellRoster.ps1
codex
```

Le menu est ajouté au profil de l’utilisateur actuel pour l’hôte PowerShell utilisé. Sous Windows, les sauvegardes, le diagnostic et le partage nécessitent Python 3.11 ou une version ultérieure. WSL conserve un environnement distinct.

## Utiliser le menu

| Touche | Action |
| --- | --- |
| ↑ / ↓ · Entrée | Choisir un profil ou une action et valider |
| E · Entrée | Ajouter un compte via la page de connexion ouverte par Codex |
| S · Entrée | Modifier l’ordre des comptes si au moins deux sont visibles |
| R · Entrée | Actualiser les quotas et les heures locales de renouvellement |
| G · Entrée | Parcourir l’historique de tous les dossiers de projet |
| O · Entrée | Ouvrir l’historique partagé. Sous Windows, activez d’abord le partage |
| Échap | Quitter le sélecteur ou annuler le déplacement |

**Pour déplacer le quatrième compte en deuxième position**, choisissez **Reorder**, sélectionnez le quatrième compte et appuyez sur Entrée. Remontez de deux lignes puis validez. L’ordre devient 1, 4, 2, 3. Le profil principal reste dans `~/.codex`.

Le menu affiche uniquement les périodes de quota communiquées par Codex. L’actualisation relit les valeurs courantes. Quittez avec `/exit` pour rester connecté. La commande `/logout` peut affecter les autres onglets utilisant le même profil.

## Historique partagé facultatif · expérimental

Les profils sont séparés par défaut. Gardez vos comptes personnels et professionnels séparés si vous n’êtes pas autorisé à partager leurs données. Le partage inclut les profils locaux de cet ordinateur, même ceux que vous ajouterez plus tard. Il ne synchronise pas un Mac et un PC Windows.

> [!WARNING]
> Reprendre une conversation avec un autre compte peut transmettre les échanges précédents à ce compte. Les conversations, les archives, les bases de données locales, les compétences et le cache des extensions sont partagés. La modification ou la suppression d’un fichier partagé peut affecter tous les profils liés. Les identifiants de connexion et les paramètres MCP restent séparés.

Ajoutez un deuxième compte et fermez toutes les sessions Codex avec `/exit`. De retour dans le terminal, vérifiez la portée du partage puis confirmez avec `Y` et Entrée. L’outil sauvegarde les fichiers de conversation locaux et certaines bases de données avant de relier les profils.

```shell
codex profiles share
codex profiles status
```

Lancez `codex` et tapez `/resume` dans Codex. Si une conversation manque, vérifiez les filtres de dossier et d’archives. Fermez la session d’origine avant de reprendre cette conversation ailleurs. Si l’affichage intégré est indisponible, essayez `codex profiles history`. En cas de problème avec le terminal ou les extensions, `codex profiles plain` démarre Codex sans la passerelle locale.

## Maintenance

| Commande | Fonction |
| --- | --- |
| `codex profiles help` | Afficher les commandes de votre plateforme |
| `codex profiles status` | Vérifier l’état des profils et du partage |
| `codex profiles backup` | Créer une sauvegarde locale de l’historique et la vérifier |
| `codex profiles diagnose` · `codex profiles compare` | Consulter les différences de profils prises en charge |
| `codex profiles unshare` | Rétablir les dossiers d’origine. L’historique de la période de partage reste dans le profil principal |
| `codex profiles disable` | Désactiver le sélecteur et lancer directement Codex CLI |
| `codex profiles enable` | Réactiver le sélecteur sans réinstallation |
| `codex profiles uninstall` | Rétablir les dossiers séparés et retirer le menu du fichier de démarrage du shell actuel |

**Mise à jour depuis la version 5.4.** Reprenez les étapes d’installation ci-dessus avec le script 5.5 adapté à votre shell. Ouvrez un nouveau terminal et vérifiez que `codex profiles help` affiche les trois nouvelles commandes.

**Désactiver temporairement le menu.** Exécutez `codex profiles disable` dans le terminal. Les commandes `codex` et `codex resume` utilisent alors la configuration Codex par défaut du shell, même dans les nouveaux onglets. Les sessions en cours et les dossiers partagés restent inchangés. Pour réactiver le menu, exécutez `codex profiles enable`.

**Retirer le menu.** Fermez les sessions Codex avec `/exit`. Pour sauvegarder l’historique à jour, exécutez `codex profiles backup`. Lancez `codex profiles uninstall`, puis tapez `Y` et appuyez sur Entrée pour confirmer. Appuyez simplement sur Entrée pour annuler. Les comptes enregistrés, les conversations et les sauvegardes sont conservés. Les conversations de la période de partage restent dans le profil principal. Rouvrez vos terminaux. Pour utiliser à nouveau ShellRoster, répétez l’installation.

Sous Windows, répétez la désinstallation dans chaque hôte PowerShell où vous avez installé le menu. Si le menu reste désactivé après la réinstallation, exécutez `codex profiles enable`.

Consultez les [particularités de chaque plateforme](docs/behavior.md) avant de modifier les paramètres et les [précautions de confidentialité](SECURITY.md) avant de signaler un problème. [Tests et contributions](CONTRIBUTING.md) · Aucune licence n’a été ajoutée.
