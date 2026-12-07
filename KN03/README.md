# KN03: OpenTofu I – Infrastruktur als Code

Ab jetzt baue ich die Infrastruktur nur noch mit Code. Die AWS-Konsole brauche ich nur noch zum Kontrollieren.

Ordner:

- [A/main.tf](A/main.tf): nur die Security Group (Teil A)
- [B/main.tf](B/main.tf) und [B/cloud-init-template.yaml](B/cloud-init-template.yaml): Security Group, Instanz und cloud-init (Teil B und C)
- [D/review.md](D/review.md) und [D/review-config-fixed.tf](D/review-config-fixed.tf): das Review (Teil D)
- [.gitignore](.gitignore): State-Dateien und `.terraform/` kommen nicht ins Git

## A) Setup & der Zyklus

### A1) Installation und Zugangsdaten

OpenTofu habe ich von der offiziellen GitHub-Seite heruntergeladen. Die Checksumme habe ich mit der `SHA256SUMS`-Datei geprüft und `tofu.exe` in meinen Ordner `C:\Users\nicos\bin` gelegt.

![tofu -version](img/a1-version.png)

**Credentials-Routine:** Im Learner Lab bei **AWS Details → AWS CLI → Show** die drei Zeilen (`aws_access_key_id`, `aws_secret_access_key`, `aws_session_token`) in `C:\Users\nicos\.aws\credentials` kopieren. Die Werte gelten nur so lange, wie das Lab läuft (max. 4 Stunden), danach muss ich das wiederholen. Die Datei liegt nur auf meinem Laptop und kommt nie ins Repo.

### A2) Der Zyklus mit einer Security Group

Datei: [A/main.tf](A/main.tf). Darin: der `terraform`-Block mit dem AWS-Provider, der Provider mit Region `us-east-1` und eine Security Group `KN03-SG-Nico` mit Port 22 und 80.

**`tofu init`** lädt den AWS-Provider herunter (in den Ordner `.terraform/`).

**`tofu plan`** zeigt, was passieren würde. `+ create` heisst, dass die Security Group neu erstellt wird:

![erster plan](img/a2-plan1.png)

![erster plan, Ende](img/a2-plan1-ende.png)

**`tofu apply`** erstellt die Security Group. In der Konsole sieht man sie mit dem Namen `KN03-SG-Nico`:

![Security Group in der Konsole](img/a2-sg-konsole.jpg)

**`tofu plan` nochmals direkt nach dem apply:**

![plan ohne Änderungen](img/a2-plan2.png)

> **Was zeigt `tofu plan` direkt nach einem erfolgreichen apply, und warum ist das der Unterschied zu einem Bash-Skript?**
> Es zeigt `No changes. Your infrastructure matches the configuration.` OpenTofu vergleicht, was in der Datei steht, mit dem, was in AWS wirklich existiert, und macht nur den Unterschied. Das ist **deklarativ**: Ich beschreibe den Zielzustand. Ein Bash-Skript mit `aws ec2 create-security-group` ist **imperativ**: Es führt die Befehle einfach jedes Mal aus. Beim zweiten Mal gäbe es einen Fehler ("existiert schon") oder ein Duplikat. OpenTofu kann ich beliebig oft laufen lassen, und das Ergebnis bleibt gleich (idempotent).

**Beschreibung eines Ports ändern** (`SSH` → `SSH Zugang`) und dann `plan`. Das Symbol `~` heisst, dass die Security Group angepasst und nicht neu gebaut wird:

![plan nach Änderung](img/a2-plan3.png)

**`tofu destroy`** löscht alles wieder:

![destroy](img/a2-destroy.png)

In der Konsole ist die Security Group danach weg:

![Security Group weg](img/a2-sg-weg.jpg)

## B) Instanz + Security Group + cloud-init als Code

### B1) Die Umgebung aus KN02 als Code

Datei: [B/main.tf](B/main.tf), jede Zeile ist kommentiert. Darin:

- Security Group `KN03-SG-Nico`: eingehend 22 und 80, ausgehend alles
- Instanz: Ubuntu Server 26.04 (`ami-0389f259f4c545f2e`, gesucht mit `aws ec2 describe-images` beim Owner Canonical), `t3.micro`
- `user_data = file("cloud-init-template.yaml")`: mein Template aus KN02 mit meinem Key und dem Key von Herrn van Essen. Ein Key Pair im GUI braucht es nicht mehr.
- `vpc_security_group_ids = [aws_security_group.web.id]`: der Verweis auf die Security Group
- `output "public_ip"`: gibt am Schluss die IP aus

![apply complete](img/b1-apply.png)

SSH-Login als mein cloud-init-Benutzer `nico` mit meinem Key. `cloud-init status` meldet `done`, und in `authorized_keys` stehen 2 Keys (meiner und der von der Lehrperson):

![SSH Login](img/b1-ssh.png)

> **Wie weiss OpenTofu, dass es die Security Group vor der Instanz erstellen muss?**
> In der Instanz steht `aws_security_group.web.id`. Damit verweist die Instanz auf die Security Group, und OpenTofu baut daraus einen Abhängigkeitsgraphen: Die Instanz braucht die ID der Security Group, also muss diese zuerst existieren. Im Screenshot sieht man das auch: zuerst `aws_security_group.web: Creation complete`, erst danach `aws_instance.web: Creating...`. Ich muss die Reihenfolge also nicht selbst festlegen.

### B2) Zwei Änderungen

**Änderung 1: Name-Tag der Instanz** (`KN03-Nico-Webserver` → `KN03-Nico-Web`):

![plan Tag-Änderung](img/b2-plan-tag.png)

**Änderung 2: cloud-init-Datei** (zusätzliches Paket `htop`):

![plan cloud-init-Änderung](img/b2-plan-cloudinit.png)

> **Warum wird bei der cloud-init-Änderung ersetzt und beim Tag nur angepasst?**
> Ein Tag ist nur eine Beschriftung, die AWS bei einer laufenden Instanz jederzeit ändern kann. Darum `~ update in-place`, die Instanz bleibt die gleiche (gleiche ID, gleiche IP). cloud-init läuft aber nur beim **allerersten Start** einer Instanz. Würde OpenTofu nur die User data austauschen, würde nichts passieren, weil die Instanz schon gestartet ist und cloud-init nicht mehr läuft. Die Änderung wirkt nur auf einer neuen Instanz, darum `-/+ destroy and then create replacement` mit `# forces replacement` bei `user_data`. Wichtig: Beim aktuellen AWS-Provider (v6) musste ich dafür `user_data_replace_on_change = true` setzen. Ohne diese Zeile hat der Plan die User-data-Änderung nur als `~ update in-place` angezeigt. Das wäre nutzlos, weil cloud-init gar nicht nochmals läuft. Die neue Instanz bekommt dabei auch eine neue IP.

Nach dem apply war `htop` auf der neuen Instanz installiert (`htop 3.4.1`).

## C) Zerstören ohne Angst

### C1) Alles wegwerfen und neu bauen

`tofu destroy` löscht die ganze Umgebung:

![destroy alles](img/c1-destroy.png)

In der Konsole stehen alle KN03-Instanzen auf "Beendet":

![Konsole beendet](img/c1-konsole-beendet.jpg)

Neu bauen mit **einem** Befehl, mit gemessener Zeit:

![Neubau](img/c1-neubau.png)

| Variante | Aktive Arbeitszeit | Laufzeit |
|---|---|---|
| OpenTofu (`tofu apply -auto-approve`) | ca. 5 Sekunden (einen Befehl tippen) | 22 Sekunden (gemessen) |
| Von Hand im GUI wie in KN02 | ca. 10–15 Minuten (geschätzt) | – |

Für das GUI müsste ich in KN02 die Security Group anlegen, im Assistenten das Image, den Typ, die Firewall und das Key Pair wählen und die User data hineinkopieren. Das sind viele Klicks, bei denen man sich leicht verklickt, z. B. die falsche AMI oder Port 80 vergessen. Mit OpenTofu ist das Ergebnis **jedes Mal genau gleich**, weil alles in der Datei steht. Beim GUI hängt es davon ab, ob ich jedes Mal das Gleiche anklicke. Darum muss ich auch keine Angst haben, etwas zu löschen: Es ist in 22 Sekunden wieder da.

### C2) Drift: jemand löscht etwas von Hand

Ich habe die Instanz absichtlich in der Konsole beendet (also an OpenTofu vorbei):

![Instanz von Hand beendet](img/c2-konsole-beendet.jpg)

Danach `tofu plan`:

![plan nach Drift](img/c2-plan-drift.png)

> **Wie weiss OpenTofu, dass die Instanz fehlt?**
> In der State-Datei (`terraform.tfstate`) hat OpenTofu gespeichert, welche Ressourcen es gebaut hat, z. B. die Instanz-ID `i-09980d3907c1b754f`. Bei `plan` macht es zuerst ein **Refresh**: Es fragt AWS nach jeder Ressource aus dem State. AWS sagt, dass die Instanz nicht mehr existiert, darum meldet OpenTofu `Objects have changed outside of OpenTofu` und `aws_instance.web has been deleted`. Weil die Instanz aber noch in meiner Datei steht, schlägt es `Plan: 1 to add` vor, also die Instanz neu zu bauen.

Mit `tofu apply` war alles wieder repariert:

![repariert](img/c2-repariert.png)

> **Zwei Gründe, warum `terraform.tfstate` nicht ins Git gehört:**
> 1. **Geheimnisse:** Im State steht alles im Klartext, was OpenTofu über die Ressourcen weiss, z. B. die ganze User data, IPs, IDs und bei Datenbanken sogar Passwörter. In einem Git-Repo (bei mir öffentlich) könnte das jeder lesen.
> 2. **Konflikte und veralteter Stand:** Der State ändert sich bei jedem apply. Wenn mehrere Leute ihn über Git teilen, arbeitet schnell jemand mit einer alten Version. Dann glaubt OpenTofu, Ressourcen existieren noch, die schon weg sind, oder es baut sie doppelt. Für Teams nimmt man darum ein Remote-Backend (z. B. S3 mit Locking) statt Git.

## D) KI-Review

Das ganze Review steht in **[D/review.md](D/review.md)**, die korrigierte Datei in **[D/review-config-fixed.tf](D/review-config-fixed.tf)**.

Kurz zusammengefasst, sortiert nach Schwere:

1. **Zugangsdaten im Code** (kritisch): Sie landen im Git und könnten gestohlen werden.
2. **Datenbank-Port 3306 für die ganze Welt offen** (kritisch)
3. **Falsche Region** `eu-central-1`: Im Learner Lab geht nur `us-east-1`, darum läuft es gar nicht.
4. **AMI aus einer anderen Region**: Gibt es in `us-east-1` nicht.
5. **SSH für die ganze Welt offen**
6. **Kein Key, keine User data**: Man kommt nicht rein, und es wird keine Datenbank installiert.
7. **Keine Provider-Version**
8. `t2.micro` statt `t3.micro`

Die Behauptung "läuft" stimmt also nicht. Und selbst wenn es laufen würde, wäre es ein Sicherheitsrisiko.

## Aufräumen

Am Schluss habe ich `tofu destroy` im Ordner `B` ausgeführt, damit nichts unnötig Budget braucht. Mit `tofu apply` ist alles in ca. 20 Sekunden wieder da.
