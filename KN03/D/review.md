# Review von `review-config.tf`

Ich habe die Datei nur gelesen und **nicht** ausgeführt. Die Behauptung, dass sie läuft, stimmt nicht: In diesem Zustand bricht sie im Learner Lab sofort ab, und wenn sie irgendwo laufen würde, wäre sie gefährlich.

Die Probleme sind nach Schwere sortiert, das schlimmste steht zuoberst.

| # | Schwere | Problem (Zeile) | Warum schlimm | Korrektur |
|---|---|---|---|---|
| 1 | **kritisch** (Sicherheit) | `access_key` und `secret_key` stehen direkt im Code (Z. 15–16) | Die Datei kommt ins Git. Wer das Repo sieht, hat die Zugangsdaten und kann im Konto alles machen, z. B. teure Server starten. Gelöschte Zeilen bleiben trotzdem in der Git-Historie. | Zugangsdaten raus. OpenTofu liest sie automatisch aus `~/.aws/credentials` (Credentials-Routine) oder aus Umgebungsvariablen. |
| 2 | **kritisch** (Sicherheit) | Port 3306 (Datenbank) offen für `0.0.0.0/0` (Z. 23–29) | Die Datenbank ist vom ganzen Internet aus erreichbar. Bots suchen genau solche Ports und probieren Passwörter durch. | 3306 nur intern freigeben, z. B. mit `self = true` (nur Server in derselben Security Group, also der App-Server). |
| 3 | **hoch** (läuft nicht) | Region `eu-central-1` (Z. 14) | Das Learner Lab erlaubt nur `us-east-1`. Jeder Befehl endet mit einem Berechtigungsfehler. | `region = "us-east-1"` |
| 4 | **hoch** (läuft nicht) | AMI `ami-0c55b159cbfafe1f0` (Z. 48) | AMI-IDs gelten nur in einer Region. In `us-east-1` gibt es diese ID nicht (`InvalidAMIID.NotFound`, habe ich mit der AWS CLI geprüft), und es ist ein altes Image. | Aktuelle Ubuntu-26.04-AMI für `us-east-1`: `ami-0389f259f4c545f2e` |
| 5 | **hoch** (Sicherheit) | SSH (Port 22) offen für `0.0.0.0/0` (Z. 31–37) | Jeder im Internet kann Logins versuchen. Bei einem Datenbankserver ist das unnötig. | SSH nur von der eigenen IP: `cidr_blocks = [var.my_ip]` |
| 6 | **mittel** (funktioniert nicht richtig) | Kein Key und kein `user_data` (Z. 47–55) | Niemand kann sich einloggen, und es wird gar keine Datenbank installiert. Der "Datenbankserver" ist ein leeres Ubuntu. | `user_data = file("cloud-init-db.yaml")` mit meinem Template (Keys) und dem Paket `mariadb-server` |
| 7 | **mittel** (Wartbarkeit) | Keine Provider-Version (Z. 7–9) | Beim nächsten `tofu init` wird einfach die neuste Version geholt. Ein neues Major-Release kann die Konfiguration kaputt machen. | `version = "~> 6.0"` |
| 8 | **tief** | `t2.micro` statt `t3.micro` (Z. 49) | Ältere Instanz-Generation, im Modul wird `t3.micro` verwendet. | `instance_type = "t3.micro"` |

Kleinigkeit zusätzlich: Die Security Group hat keinen `Name`-Tag, darum sieht man sie in der Konsole schlechter. Ich habe einen ergänzt.

Die korrigierte Version liegt in [review-config-fixed.tf](review-config-fixed.tf), die cloud-init-Datei dazu in [cloud-init-db.yaml](cloud-init-db.yaml). Mit `tofu validate` und `tofu plan` habe ich sie geprüft (`Plan: 2 to add`), aber nicht angewendet.
