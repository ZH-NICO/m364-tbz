# KN04: OpenTofu II – Netzwerk als Code

**Meine Gruppe: A**. Subnetz `172.31.101.0/24`, Webserver `172.31.101.10`, Datenbankserver (intern) `172.31.101.20`.

Dateien:

- [main.tf](main.tf): das ganze Netzwerk als Code
- [cloud-init-template.yaml](cloud-init-template.yaml): mein Template, jetzt mit `netcat-openbsd` (für die Intern-Instanz)
- [cloud-init-web.yaml](cloud-init-web.yaml): Kopie vom Template plus `apache2` (für die Web-Instanz)
- [.gitignore](.gitignore): State und `.terraform/` nicht ins Git

## A) Netzwerk verstehen und planen

In der Konsole unter **VPC**: Es gibt eine Standard-VPC `vpc-0dd3412c19ca2c323`.

![VPC](img/a-vpc.jpg)

Die CIDR-Blöcke der VPC und der Subnetze habe ich mit der AWS CLI aufgelistet (`Sub-KN04-A` ist mein eigenes Subnetz aus Teil B):

![Subnetze](img/a-subnetze.png)

**1. Was ist eine VPC, was ist ein Subnetz? CIDR der Standard-VPC und Anzahl Subnetze?**
Eine **VPC** (Virtual Private Cloud) ist mein eigenes, abgetrenntes Netzwerk in AWS. Andere Kunden sehen es nicht. Ein **Subnetz** ist ein Teilbereich davon, also ein kleinerer IP-Bereich in der VPC, der in einer bestimmten Availability Zone liegt. Die Standard-VPC im Learner Lab hat den CIDR-Block `172.31.0.0/16`, und es gibt **6 vordefinierte Subnetze** (je eines pro Availability Zone, je `/20`).

**2. Decken die vordefinierten Subnetze die ganze VPC ab?**
Nein. Ein `/16` hat 65'536 Adressen (`172.31.0.0` bis `172.31.255.255`). Ein `/20` hat 4'096 Adressen, also hat jedes Standard-Subnetz 16 Blöcke im dritten Oktett:

| Subnetz | Bereich |
|---|---|
| 172.31.0.0/20 | 172.31.0.0 – 172.31.15.255 |
| 172.31.16.0/20 | 172.31.16.0 – 172.31.31.255 |
| 172.31.32.0/20 | 172.31.32.0 – 172.31.47.255 |
| 172.31.48.0/20 | 172.31.48.0 – 172.31.63.255 |
| 172.31.64.0/20 | 172.31.64.0 – 172.31.79.255 |
| 172.31.80.0/20 | 172.31.80.0 – 172.31.95.255 |

Zusammen sind das 6 × 4'096 = 24'576 Adressen, also nur `172.31.0.0` bis `172.31.95.255`. Ab `172.31.96.0` ist alles frei. Darum hat das Gruppen-Subnetz einen "hohen" dritten Block (`101`): Es darf sich nicht mit den bestehenden Subnetzen überschneiden.

**3. Öffentliche vs. private IP, und was ist eine Elastic IP?**
Eine **private IP** (z. B. `172.31.101.10`) gilt nur innerhalb der VPC. Damit reden die Server untereinander, aus dem Internet erreicht man sie nicht. Eine **öffentliche IP** ist im Internet erreichbar. AWS gibt sie beim Start automatisch und nimmt sie beim Stoppen wieder weg, darum ist sie nach einem Neustart meistens eine andere. Eine **Elastic IP** ist eine statische öffentliche IP, die ich für mein Konto reserviere und einer Instanz fest zuweise. Sie bleibt gleich, auch wenn die Instanz gestoppt und wieder gestartet wird. Das braucht man z. B. für einen Webserver, damit ein DNS-Eintrag oder die Benutzer immer die gleiche Adresse haben.

**4. Liegen meine privaten IPs im Gruppen-Subnetz?**
Ja. `172.31.101.0/24` heisst: Die ersten 24 Bit (`172.31.101`) sind fest, das letzte Oktett ist frei, also `172.31.101.0` bis `172.31.101.255`. `.10` und `.20` liegen darin. Sie sind auch keine reservierten Adressen: AWS reserviert die ersten vier (`.0` bis `.3`) und die letzte (`.255`).

### Netzwerkplan

```mermaid
flowchart TB
    Internet((Internet<br/>mein Laptop))

    subgraph VPC["Standard-VPC 172.31.0.0/16 (us-east-1)"]
        subgraph SUB["Subnetz Sub-KN04-A: 172.31.101.0/24"]
            subgraph SGW["SG-Web: 22 + 80 von 0.0.0.0/0"]
                WEB["Webserver<br/>Instanz: web<br/>privat: 172.31.101.10<br/>Apache2"]
            end
            subgraph SGI["SG-Intern: 22 von 0.0.0.0/0, 3306 nur von SG-Web"]
                DB["Datenbankserver (in Vorbereitung, KN06)<br/>Instanz: intern<br/>privat: 172.31.101.20"]
            end
        end
    end

    EIP["Elastic IP IP-Web-A<br/>(statisch, z. B. 18.211.250.66)"]

    Internet -- "HTTP 80" --> EIP
    Internet -- "SSH 22" --> EIP
    EIP --- WEB
    WEB -- "MySQL 3306 (nur von SG-Web)" --> DB
    Internet -- "SSH 22 (öffentliche IP, wechselt)" --> DB
    Internet -. "3306 blockiert" .-x DB
```

## B) Das Netzwerk als Code

### B1) Subnetz und Datenquelle

In [main.tf](main.tf) liest `data "aws_vpc" "default"` die Standard-VPC, und `aws_subnet.kn04` erstellt mein Subnetz darin (`vpc_id = data.aws_vpc.default.id`).

![plan mit data](img/b1-plan-data.png)

> **Unterschied zwischen `data` und `resource`, und was zeigt der Plan für `data`?**
> Eine `resource` wird von OpenTofu **erstellt, verändert und gelöscht**, sie gehört OpenTofu. Ein `data`-Block **liest nur** etwas, das schon existiert (hier die Standard-VPC), damit ich deren Werte wie die ID benutzen kann, ohne sie fest in den Code zu schreiben. OpenTofu verändert oder löscht dabei nie etwas. Im Plan sieht man darum kein `+ create` für die VPC, nur `data.aws_vpc.default: Reading...` und `Read complete ... [id=vpc-0dd3412c19ca2c323]`. Erstellt werden nur die 6 Ressourcen.

### B2) Zwei Security Groups

- **SG-Web-KN04-A**: eingehend 22 und 80 von `0.0.0.0/0`
- **SG-Intern-KN04-A**: eingehend 22 von `0.0.0.0/0`, **3306 nur mit `security_groups = [aws_security_group.web.id]`**

> **Warum ist "3306 nur von SG-Web" sicherer als "3306 vom ganzen Subnetz"?**
> Bei "ganzes Subnetz" (`172.31.101.0/24`) dürfte jede Maschine, die irgendwann in diesem Subnetz läuft, auf die Datenbank zugreifen, z. B. ein Testserver oder eine kompromittierte Instanz. Mit "nur von SG-Web" hängt die Erlaubnis an der Security Group und nicht an einer IP: Nur Instanzen, die die SG-Web haben, also mein Webserver, kommen auf Port 3306. Das ist das Prinzip "so wenig Zugriff wie nötig", und es funktioniert auch noch, wenn sich IPs ändern.

### B3) und B4) Instanzen, feste IPs und Elastic IP

- `web`: `subnet_id`, `private_ip = 172.31.101.10`, SG-Web, `cloud-init-web.yaml` (mit apache2)
- `intern`: `private_ip = 172.31.101.20`, SG-Intern, `cloud-init-template.yaml`
- `aws_eip.web` mit Tag `IP-Web-A`
- Outputs: Elastic IP und beide privaten IPs

![apply mit outputs](img/b4-apply.png)

### B5) Funktionstests

**Test 1: Webseite über die Elastic IP**

![Test 1](img/b5-test1-web.png)

Hinweis: Im Schulnetz blockiert die Firewall (FortiGuard) HTTP-Aufrufe direkt auf eine IP-Adresse. Darum kommt bei `http://18.211.250.66` die Seite "FortiGuard Intrusion Prevention - Access Blocked". Der AWS-DNS-Name `ec2-18-211-250-66.compute-1.amazonaws.com` zeigt auf genau die gleiche Elastic IP (siehe `nslookup` im Screenshot) und kommt durch: Die Antwort ist die **Apache2 Ubuntu Default Page: It works**. Port 80 und Webserver funktionieren also. Von einem Netz ohne diesen Filter geht auch `http://18.211.250.66` direkt im Browser.

**Test 2: SSH auf die Web-Instanz** (über die Elastic IP):

![Test 2](img/b5-test2-ssh.png)

**Test 3: Interner Verbindungstest** von `web` auf die **private** IP von `intern`:

![Test 3](img/b5-test3-intern.png)

**Test 4: Negativtest** auf Port 3306 der öffentlichen IP von `intern` (35.175.191.214) von meinem Laptop aus:

![Test 4](img/b5-test4-negativ.png)

`TcpTestSucceeded : False`: Die Verbindung läuft ins Timeout, weil die SG-Intern Port 3306 nur von der SG-Web erlaubt. Dass ich die richtige IP getestet habe, zeigen die Instanz-Details der Intern-Instanz (Name `intern`, ID `i-022fbf94342e2fd30`, öffentliche IP `35.175.191.214`):

![Intern Details](img/b5-intern-details.jpg)

## C) Was bleibt, was ändert sich?

**Vorher** (beide laufen):

![Konsole vorher](img/c-konsole-vorher.jpg)

![IPs vorher](img/c-vorher.png)

**Gestoppt** (über die Konsole, Instance-Status → Instance stoppen):

![Konsole gestoppt](img/c-konsole-gestoppt.jpg)

![IPs gestoppt](img/c-gestoppt.png)

**Nachher** (wieder gestartet):

![Konsole nachher](img/c-konsole-nachher.jpg)

![IPs nachher](img/c-nachher.png)

| Adresse | Vorher | Gestoppt | Nachher | Gleich? |
|---|---|---|---|---|
| Private IP web | 172.31.101.10 | 172.31.101.10 | 172.31.101.10 | ja |
| Private IP intern | 172.31.101.20 | 172.31.101.20 | 172.31.101.20 | ja |
| Elastic IP web | 18.211.250.66 | 18.211.250.66 | 18.211.250.66 | ja |
| Öffentliche IP intern | 35.175.191.214 | – (keine) | 13.222.141.88 | **nein** |

> **Warum bleibt die private IP, warum die Elastic IP, und warum ändert sich die normale öffentliche IP?**
> Die **private IP** gehört zur Netzwerkkarte der Instanz in meinem Subnetz, und ich habe sie fest im Code vorgegeben (`private_ip`). Die Netzwerkkarte bleibt auch beim Stoppen bestehen, darum bleibt die IP gleich. Die **Elastic IP** ist für mein Konto reserviert und fest mit der Instanz verknüpft. Sie gehört mir, bis ich sie freigebe, darum ist sie nach dem Start wieder da. Die **normale öffentliche IP** kommt aus einem gemeinsamen Pool von AWS und ist nur "ausgeliehen": Beim Stoppen gibt AWS sie zurück (darum ist sie im gestoppten Zustand leer), und beim Start bekommt die Instanz irgendeine neue aus dem Pool.

**Beide Instanzen liegen in meinem Subnetz:** In den Instanz-Details steht bei der Intern-Instanz `Subnetz-ID: subnet-0ad2fa4ddb25d9b54 (Sub-KN04-A)`, siehe Screenshot oben bei Test 4. In der Instanz-Liste habe ich ausserdem nach dieser Subnetz-ID gefiltert, und beide Instanzen (`intern` und `web`) erscheinen.

**Aufräumen:** `tofu destroy`

![destroy](img/c-destroy.png)

Danach ist unter **Elastic IPs** keine Adresse mehr vorhanden. Die Elastic IP wurde also freigegeben und kostet nichts:

![Elastic IP freigegeben](img/c-eip-freigegeben.jpg)
