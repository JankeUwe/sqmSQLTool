# sqmSQLTool — Changelog

## [1.9.276.0] - 2026-12-26

### Erweiterung: Invoke-sqmHealthReport mit Query Store, Statistiken, SET-Optionen und AlwaysOn

- Neue Abschnitte `QueryStore` (Top-Abfragen und Probleme der letzten 7 Tage, nur lesend), `Statistics` (veraltete, nie aktualisierte und NORECOMPUTE-Statistiken), `SetOptions` und `AlwaysOn` (Replikat- und Datenbankstatus, Queues, Distributed AGs).
- Der Abschnitt `Security` prueft zusaetzlich Logins (`Invoke-sqmLoginAudit`, letzter Zugriff nur mit `-InDepth`) und Verschluesselung (`Test-sqmEncryptionStatus`). Scheitert ein Teil, laufen die anderen weiter.
- `-Database` gilt jetzt auch fuer QueryStore, Statistics und SetOptions.
- Laufzeitvarianz aus dem Query Store erscheint im Bericht nur als Info, weil sie auch bei Abfragen unter 1 ms anschlaegt.

### Neu: Get-sqmSetOptionRisk

- Findet Prozeduren, Funktionen, Trigger, Views und Tabellen, die mit ANSI_NULLS oder QUOTED_IDENTIFIER OFF angelegt wurden. Warning, wenn die Datenbank gefilterte Indizes, indizierte Views oder indizierte berechnete Spalten hat (Fehler 1934 moeglich), sonst Info.

### Fix: Get-sqmDistributedAgHealth bei benannten Instanzen

- Die Berichtsdateien uebernahmen den Backslash aus dem Instanznamen in den Dateinamen.

## [1.9.275.0] - 2026-12-22

### Neu: Test-sqmLinkedServer (alle Linked Server einer Instanz testen)

- Prueft jeden Linked Server mit `sp_testlinkedserver` und liefert je Server Status, Fehlertext des Providers, Provider, Datenquelle, Login-Mapping und Dauer. Ein Fehler bricht den Lauf nicht ab. Filter `-LinkedServer` / `-ExcludeLinkedServer`, `-TimeoutSeconds`, Bericht als HTML und CSV.
- Der Test gilt nur fuer den ausfuehrenden Login und prueft nur den Verbindungsaufbau, keine Rechte auf entfernte Objekte und kein MSDTC.
- Getestet unter Windows PowerShell 5.1 gegen SQL Server 2025 (Linux) mit Linked Servern auf SQL Server 2022: OK, falsches Passwort, nicht erreichbarer Host. Andere Provider (Oracle, PostgreSQL) nicht getestet.

## [1.9.274.0] - 2026-12-21

### Neu: Get-sqmProviderInventory listet den SSIS-Katalog (SSISDB)

- Neuer Viewer-Tab `SSIS-Katalog`: Ordner, Projekt, Paket, Version, letztes Deployment, deployender Account, Environment-Referenzen, Starts in der Katalog-Historie, letzter Start und Status. In `SQL-Instanzen` zusaetzlich die Spalte `SSIS-Pakete (SSISDB)`.
- Braucht sysadmin oder `ssis_admin` in SSISDB. Fehlt das Recht, gilt der Scan als unvollstaendig (keine Datei), statt eine gefilterte Liste zu liefern.
- `-HideDatabaseOwner` ersetzt auch den deployenden Account durch `sa`. Auf AG-Secondaries wird der Katalog nicht gelesen (Hinweis im Pruefbericht).
- Gestartet werden nur Einstiegspakete gezaehlt; Child-Pakete erscheinen ohne Starts.
- Getestet unter Windows PowerShell 5.1 gegen SQL Server 2022 mit nachgebildeten Katalogtabellen. Nicht gegen einen echten SSIS-Katalog getestet.

## [1.9.273.0] - 2026-12-21

### Fix: Update-Nachfrage darf bei automatisierter Ausfuehrung nie erscheinen

- Zusaetzlich zu den bisherigen Pruefungen (nicht interaktive Sitzung, `-NonInteractive`) fragt der Modulimport nicht mehr in Sitzung 0, bei Skriptaufrufen (`-File`, `-Command`, `-EncodedCommand`, `*.ps1`) ohne `-NoExit` und bei umgeleiteter Eingabe. Betrifft vor allem geplante Tasks unter einem angemeldeten Benutzer.
- Wer per Skript startet und das Update trotzdem will: `Update-sqmModule` aufrufen oder `UpdateMode Auto` setzen.

## [1.9.272.0] - 2026-12-19

### Neu: Set-sqmServerAudit und Get-sqmServerAuditLog (SQL Server Audit)

- `Set-sqmServerAudit` legt in einem Aufruf Server Audit (Dateiziel), Serverspezifikation und optional die Objektueberwachung einzelner Tabellen an (`-Database`, `-ObjectName`). Wiederholte Aufrufe aendern nur die uebergebenen Parameter. `-ExcludeLoginNoise` filtert ausschliesslich erfolgreiche Logins der genannten Konten, `-Disable` schaltet aus, `-Remove` entfernt Audit und Spezifikationen (Dateien bleiben). `-AuditGuid` fuer weitere AG-Replikate.
- `Get-sqmServerAuditLog` liest die Ereignisse mit Aktionsnamen, lokaler Zeit und UTC, angemeldetem und ausfuehrendem Login; Filter nach Zeit, Login, Datenbank, Objekt, Aktion, nur Fehlschlaege. `-Summary` zeigt die Laermquellen, `-Status` ob die Audits wirklich aufzeichnen, `-OutputPath` schreibt CSV und HTML.
- Getestet unter Windows PowerShell 5.1 gegen SQL Server 2025 (Linux). Nicht getestet: AlwaysOn-Replikate und aeltere SQL-Versionen.

### Neu: Compare-sqmServerConfiguration -CompareDatabases zeigt Datenbanken nebeneinander

- TXT- und HTML-Bericht listen alle Benutzerdatenbanken Source | Target: vorhanden, Owner, Recovery, Collation, Compat-Level, Status, Groesse. Unterschiede sind farbig, auch bei der Groesse. Abweichungstabelle und Rueckgabeobjekt sind unveraendert.

## [1.9.271.0] - 2026-12-18

### Fix: Agent-Standardjobs (AgLoginSync u.a.) haengen ohne Log und Fehler

- Der Wrapper `generic-invoke.ps1` setzt `SQMSQLTOOL_SKIP_AUTO_UPDATE=1`, bevor er das Modul importiert. Sonst lief im Agent-Job die Update-Pruefung des Modulimports (bei `UpdateMode Auto` oder ohne Netz/Share) vor jedem Logeintrag und kehrte nie zurueck.
- `Import-Module -Force` entfernt (kein Neuladen noetig).
- Der Wrapper schreibt Start, Modul geladen, Aufruf und Fertig mit Uhrzeit in die Step-Ausgabe (Jobverlauf) sowie das Ergebnis der Funktion. Haengt ein Job wieder, sieht man, wo.
- Bestehende Jobs: Wrapper neu schreiben lassen mit `Install-sqmStandardJob -Name AgLoginSync -Force` (auf jedem Replikat).

## [1.9.270.0] - 2026-12-17

### Neu: New-sqmCertificateRequest findet auch abgelaufene TLS-Zertifikate im Windows-Zertifikatsspeicher

- `-Expired` / `-ExpiringWithinDays` pruefen zusaetzlich `LocalMachine\My` des SQL-Server-Hosts (remote per PowerShell-Remoting): das an die Instanz gebundene Zertifikat sowie Server-Authentication-Zertifikate mit Private Key, deren DNS-Name zum Host oder AG-Listener passt.
- Kein Request, wenn ein gueltiger Nachfolger existiert (dann Hinweis auf `Set-sqmSqlTlsCertificate`) oder SQL Server an ein noch gueltiges Zertifikat gebunden ist.
- Neu: `-Thumbprint` nimmt ein Zertifikat aus dem Speicher als Vorlage (Subject, SANs, IP-Adressen). Neue Ergebniseigenschaft `ExistingThumbprint`.
- Ist SQL Server nicht erreichbar, wird der Speicher trotzdem geprueft.
- Bestelldatenblatt fuer SSL nennt `Install-sqmCertificate ... -SetSqlServerSslCert`.

## [1.9.269.0] - 2026-12-17

### Neu: New-sqmCertificateRequest -Expired / -ExpiringWithinDays

- `-Expired` sucht die abgelaufenen Zertifikate in `-Database` (Standard master) und erzeugt je Zertifikat einen Request mit diesem als Vorlage. `-ExpiringWithinDays 60` nimmt zusaetzlich die bald ablaufenden mit.
- Uebersprungen mit Warnung: Zertifikate ohne Private Key (Partner-Public-Keys) und solche mit gueltigem Nachfolger mit gleichem Subject. Systemzertifikate (`##...`, `MS_...`) werden ignoriert.
- Vorlage: Service-Broker- und TDE-Zertifikate werden am Verwendungszweck erkannt.

### Behoben

- `certreq.exe` laeuft mit `-q`. Ohne Administratorrechte zeigte es einen Dialog und die Funktion blieb haengen.
- Subject ohne DN-Form (`CREATE CERTIFICATE ... WITH SUBJECT = 'Text'`) wird zu `CN=Text`, umschliessende Anfuehrungszeichen werden entfernt. Freitext landet nicht in den SANs.
- `-SqlInstance 'host,port'`: der Port gehoert nicht mehr in Subject und SANs.
- Zertifikatsnamen mit in Dateinamen verbotenen Zeichen brechen die Ausgabe nicht mehr.

## [1.9.268.0] - 2026-12-15

### Neu: Invoke-sqmNtfsSetup wirkt auch unterhalb der Verzeichnisse, sysadmin-Gruppen standardmaessig

- **Unterhalb nachziehen und bereinigen:** Unter jedem Verzeichnis werden Ordner und Dateien durchsucht. Wo die Vererbung unterbrochen ist (protected DACL) und ein vergebenes Konto kein ausreichendes Recht hat, wird es explizit gesetzt. Explizite Eintraege der zu entfernenden Konten (`-RemoveInsecureAccounts`, `-RemoveAccount`) werden auch auf Unterordnern und Dateien entfernt. Der Aussperrschutz gilt je Element, die Aenderung wird je Element nachgelesen. Reparse Points (Junctions, Symlinks, Mountpoints), `System Volume Information` und `$RECYCLE.BIN` werden nicht betreten. Verzeichnisse, die unter einem anderen angegebenen Verzeichnis liegen, werden nur einmal durchsucht. `-WhatIf` zeigt je Verzeichnis die Anzahl der betroffenen Elemente.
- `-SkipSubtree` schaltet das ab (altes Verhalten), `-SkipFiles` ueberspringt nur die Dateien (spart Zeit bei sehr vielen Dateien, z. B. Backup-Ordner).
- Ergebnisobjekt: neu `SubtreeScanned`, `SubtreeGranted`, `SubtreeRemoved`. Nicht lesbare Elemente werden als Fehler gemeldet (Status PartialFailure).
- **`-IncludeSysadminGroups` ist jetzt standardmaessig an** (`$true`). Abschalten mit `-IncludeSysadminGroups:$false`. Der Parameter ist ein `[bool]`, kein Switch mehr: ohne Wert angeben geht nicht. Schlaegt das Lesen der sysadmin-Rolle fehl (keine Verbindung, fehlende Berechtigung), laeuft die Funktion mit Warnung ohne diese Gruppen weiter statt abzubrechen.

## [1.9.267.0] - 2026-12-15

### Neu: Invoke-sqmNtfsSetup -IncludeSysadminGroups

Berechtigt zusaetzlich die Windows-Gruppen, die Mitglied der sysadmin-Rolle der Instanz sind (also die bei der Installation angegebenen sysadmin-Gruppen und spaeter hinzugefuegte). Gelesen aus `sys.server_principals` / `sys.server_role_members`; deaktivierte Logins, `NT SERVICE\*`, `NT AUTHORITY\*` und `BUILTIN\*` bleiben aussen vor, Windows-Benutzer und SQL-Logins ebenfalls. Gruppen, die auf dem Rechner nicht aufloesbar sind, werden mit Warnung uebersprungen. Das Verbindungskonto muss die Rollenmitglieder sehen koennen (VIEW ANY DEFINITION oder sysadmin).

## [1.9.266.0] - 2026-12-15

### Neu: Invoke-sqmNtfsSetup kann Standardkonten vergeben und unsichere Konten entfernen

Bisher hat `Invoke-sqmNtfsSetup` (Alias `Set-sqmSqlDirectoryPermissions`) nur Rechte vergeben. Fuer das Haerten der SQL-Verzeichnisse (Data, Log, TempDB, Backup, automatisch ermittelt) gibt es drei neue Parameter. Ohne sie aendert sich nichts am bisherigen Verhalten.

- `-IncludeStandardAccounts`: vergibt zusaetzlich Administrators, SYSTEM und die NT SERVICE-Konten der Instanz (`MSSQLSERVER` / `SQLSERVERAGENT`, bei benannter Instanz `MSSQL$NAME` / `SQLAgent$NAME`). Nicht aufloesbare Konten werden mit Warnung uebersprungen, gleiche SIDs nur einmal vergeben.
- `-RemoveInsecureAccounts`: entfernt Everyone, BUILTIN\Users und CREATOR OWNER von den Verzeichnissen. `-RemoveAccount` nimmt weitere Konten oder SIDs.
- Abgleich ueber SID, unabhaengig von der Sprache des Betriebssystems. Ist ein Eintrag nur vom Elternordner geerbt, wird die Vererbung am Verzeichnis abgeschaltet (geerbte Eintraege bleiben zuerst als explizite erhalten) und der Eintrag danach entfernt. An Laufwerkswurzeln wird nie die Vererbung abgeschaltet.
- Aussperrschutz: bleibt nach dem Entfernen weder fuer Administrators, SYSTEM noch fuer ein vergebenes Konto ein Allow-Eintrag mit Modify/FullControl uebrig, wird das Verzeichnis nicht angefasst und als Fehler gemeldet. Ein Konto, das gleichzeitig vergeben wird, wird nie entfernt.
- Der ACL-Backup (SDDL je Verzeichnis) wird wie bisher vor jeder Aenderung geschrieben, `-WhatIf` zeigt Vergeben und Entfernen. Das Ergebnisobjekt hat neu `Removed` und `RemovedAccounts`.
- Betrifft nur die Verzeichnisse selbst und was darunter erbt. Dateien und Unterordner mit eigenen expliziten Eintraegen fuer die entfernten Konten bleiben unveraendert.

### Fehler behoben: Konten mit englischem Namen auf nicht-englischem Windows

`-Account 'BUILTIN\Administrators'` liess sich auf deutschem Windows nicht aufloesen (dort `VORDEFINIERT\Administratoren`). `-Account` nimmt jetzt auch SIDs, und die englischen Namen der Standardkonten werden ueber ihre SID erkannt.

ACLs werden ueber den DACL-Teil gelesen und geschrieben statt ueber `Get-Acl`/`Set-Acl`. Dadurch braucht das Setzen keine `SeSecurityPrivilege` mehr, die eine nicht erhoehte Sitzung nicht hat.

## [1.9.265.0] - 2026-12-15

### Fehler behoben: Repair-sqmTempDbStartup konnte im /f-Modus nicht verbinden

Im `/f`-Modus gilt Single-User: die eine erlaubte Verbindung belegte ein anderer Prozess (Fehler 18461 "Server is in single user mode"). Der Start erfolgt jetzt zusaetzlich mit `/m"sqmSQLToolTempDbRepair"`, damit nur die Funktion selbst (gleicher Application Name) verbinden darf.

## [1.9.264.0] - 2026-12-15

### Neu: Repair-sqmTempDbStartup - Instanz startet nicht, weil das tempdb-Verzeichnis fehlt

Ist der in master hinterlegte tempdb-Pfad (z. B. `I:\daten`) geloescht oder nicht beschreibbar, startet die Instanz normal nicht mehr. Im Single-User-Modus verbindet `Invoke-DbaQuery` nicht, weil dbatools mehrere Verbindungen oeffnet.

- Stoppt den Dienst, legt Zielverzeichnisse an, setzt das Dienstkonto auf Vollzugriff und prueft per Schreibprobe.
- Startet mit `net start ... /f /T3608`. Die Startparameter in der Registry bleiben unveraendert, es gibt nichts zurueckzubauen.
- Verbindet mit genau einer SqlClient-Verbindung ohne Pooling und setzt `ALTER DATABASE tempdb MODIFY FILE` je Datei (mit `-DataPath`/`-LogPath` anderer Ort, ohne Angabe nur Verzeichnis neu anlegen).
- Startet danach normal und liest die Pfade zur Kontrolle zurueck. Der Normalstart wird auch nach einem Fehler versucht.
- Nur lokal, als Administrator. Nicht gegen eine echte Engine getestet (nur Syntaxpruefung).

## [1.9.263.0] - 2026-12-14

### Fehler behoben: Service-Broker-Endpoint gehoerte dem Ausfuehrenden

`Enable-sqmServiceBroker` und `Invoke-sqmServiceBrokerAlwaysOn` legten `SSBEndpoint` ohne `AUTHORIZATION` an, Eigentuemer war damit das ausfuehrende Konto (bei Zugriff ueber eine Windows-Gruppe mit eigenem Login). Derselbe Fehlertyp wie bei `Install-sqmDiscoveryRole` in 1.9.262.0.

- Neue Endpoints gehoeren `sa` (ueber die SID 0x01, auch wenn `sa` umbenannt ist).
- Ein vorhandener `SSBEndpoint` mit anderem Owner wird beim naechsten Lauf auf `sa` umgesetzt. SQL Server loescht dabei alle Berechtigungen auf dem Endpoint; `GRANT` und `DENY` werden in derselben Transaktion wieder gesetzt. Der alte Owner steht im Log und bei `Enable-sqmServiceBroker` in `PreviousEndpointOwner`, sein Login wird nicht geloescht.
- `New-sqmAvailabilityGroup`: Endpoint-Owner ist weiterhin das Dienstkonto, wenn es schon sysadmin ist, sonst `sa` ueber die SID. Die Ausweichloesung "erstes sysadmin-Login" entfaellt, das konnte das Konto des Ausfuehrenden sein. Vorhandene Mirroring-Endpoints werden nicht geaendert.

Live geprueft gegen SQL Server 2025 (Linux-Container); der Zugriff ueber eine Windows-Gruppe liess sich dort nicht nachstellen.

## [1.9.262.0] - 2026-12-14

### Fehler behoben: Install-sqmDiscoveryRole machte den Ausfuehrenden zum Eigentuemer der Serverrolle

Die Serverrolle wurde ohne `AUTHORIZATION` angelegt und gehoerte damit dem Konto, das die Funktion ausfuehrte. Griff dieses Konto nur ueber eine Windows-Gruppe auf den Server zu, legte SQL Server dabei ausserdem ein eigenes Login dafuer an.

- Die Serverrolle gehoert jetzt `sa` (ueber die SID 0x01 ermittelt, auch wenn `sa` umbenannt ist), die Datenbankrollen weiterhin `dbo`.
- Bereits falsch angelegte Rollen werden beim naechsten Lauf umgesetzt. Neue Ergebnisfelder: `RoleOwnerCorrected`, `PreviousRoleOwner`, `DatabaseRoleOwnersCorrected`; der Status ist dann `Warnung`. Ein fuer den alten Owner angelegtes Login wird gemeldet, aber nicht geloescht.
- `Test-sqmDiscoveryAccess` meldet eine Standardrolle, die nicht `sa` gehoert (neues Feld `RoleOwner`).
- `Enable-sqmMonitoringAccess`: die Serverrolle wurde fest mit `AUTHORIZATION [sa]` angelegt, was bei umbenanntem `sa` scheiterte; jetzt ueber die SID, und ein abweichender Owner wird umgesetzt.

Live geprueft gegen SQL Server 2025 (Linux-Container) mit einem SQL-Login als Ausfuehrendem. Das stillschweigend angelegte Windows-Login liess sich dort nicht nachstellen, weil kein Windows-Server zur Verfuegung stand.

## [1.9.261.0] - 2026-12-11

### Fehler behoben: Test-sqmEncryptionStatus gab bei fehlendem ForceEncryption-Wert die falsche Ursache an

Lieferte `sys.dm_server_registry` keine Zeile fuer `ForceEncryption`, meldete der Befund "Force Encryption" pauschal ein fehlendes VIEW SERVER STATE, auch fuer einen sysadmin. Jetzt liest die Funktion den Wert unter Windows zusaetzlich mit `xp_instance_regread`. Ist er auch dort nicht gesetzt, sagt der Befund das (SQL Server nutzt dann den Standard "aus"); die Berechtigung wird nur noch genannt, wenn sie wirklich fehlt. Ausserdem gilt ein sysadmin in der Rechtepruefung immer als berechtigt. Nicht live geprueft: die Instanz, bei der der Wert fehlte, steht im Lab nicht zur Verfuegung; getestet per Mock.

## [1.9.260.0] - 2026-12-11

### Geaendert: Test-sqmEncryptionStatus schreibt den HTML-Report standardmaessig

Wie die uebrigen Report-Funktionen schreibt `Test-sqmEncryptionStatus` jetzt bei jedem Lauf HTML, TXT und CSV in den eigenen Unterordner (`<config>\EncryptionStatus`) und oeffnet den HTML-Report; `-NoOpen` unterdrueckt das Oeffnen. Der Schalter `-Report` entfaellt, `-OutputPath` und `-WhatIf` bleiben.

### Entfernt: New-sqmSetupReport

Die Funktion `New-sqmSetupReport` (animierter HTML-Replay eines Setup-Event-Streams) ist veraltet und wurde samt Tests und Dokumentation entfernt. `Write-sqmSetupEvent` bleibt unveraendert.

## [1.9.259.0] - 2026-12-11

### Neu: Test-sqmEncryptionStatus prueft die Verschluesselung einer Instanz und gibt Empfehlungen aus

Bisher pruefte jede Funktion nur einen Teil: `Get-sqmTlsStatus` den Host, `Get-sqmUnencryptedConnection` die offenen Verbindungen, `Get-sqmCertificateReport` die Zertifikate. `Test-sqmEncryptionStatus` fasst die Frage "Wie gut ist diese Instanz verschluesselt?" in einem Aufruf zusammen, bewertet jeden Punkt mit OK, Info, Warning oder Critical und liefert je Befund eine Empfehlung und, wo es eine gibt, einen fertigen Befehl oder ein T-SQL-Geruest.

- Verbindungen: Force Encryption, Strict Encryption (TDS 8.0, ab SQL Server 2022), gebundenes Zertifikat oder selbstsigniertes Standardzertifikat, aktuell offene unverschluesselte Remote-Verbindungen mit den haeufigsten Programmen, Authentifizierung (NTLM statt Kerberos), AG-/Mirroring- und Service-Broker-Endpoints (kein Verschluesselungsschutz, nur "supported", RC4), Linked Server mit veralteten Providern.
- Ruhende Daten: TDE-Abdeckung der Benutzerdatenbanken, Schluessellaenge, laufende Verschluesselung, TDE-Zertifikat (kein Eintrag ueber eine Sicherung des privaten Schluessels ist Critical, abgelaufen ist Warning), Backup-Verschluesselung im msdb-Verlauf (TDE-Datenbanken gelten als geschuetzt).
- Mit `-CheckOperatingSystem`: SCHANNEL-Protokolle (TLS 1.0/1.1/1.2) und das gebundene Zertifikat im Computerspeicher (vorhanden, privater Schluessel, Ablauf, Hostname, Schluessellaenge, Signatur, Kette, Server Authentication). Lokal oder per PowerShell-Remoting.
- Mit `-IncludeColumnEncryption`: Always Encrypted und Cell-Level-Schluessel (eine kleine Katalogabfrage je Datenbank, deshalb standardmaessig aus).
- Ausgabe: ein Objekt je Instanz mit Status, Zaehlern, `Findings` und nach Schwere sortierten `Recommendations`; mit `-AsFindings` ein Objekt je Befund; mit `-Report` HTML, TXT und CSV.

Nur lesender Zugriff auf Katalogsichten und DMVs (kein Scan von Tabellen- oder Indexdaten); der msdb-Verlauf wird auf `-BackupDays` (Standard 30) begrenzt. Grenzen sind in der Hilfe benannt: offene Verbindungen sind eine Momentaufnahme, die TLS-Version einer Verbindung zeigt SQL Server nicht, Backups externer Agents erscheinen im msdb ohne Schluesselangabe, BitLocker und EKM werden nicht bewertet. Ohne VIEW SERVER STATE meldet die Funktion eine Warnung, statt ein sauberes Ergebnis vorzutaeuschen.

Geprueft: Live unter Windows PowerShell 5.1 gegen SQL Server 2025 (Linux-Container) mit angelegtem Szenario (TDE mit AES_256 und AES_128, Zertifikat mit und ohne Sicherung, Endpoint in allen Modi, verschluesselte und unverschluesselte Backups); die Endpoint-Werte (`NONE, AES` fuer SUPPORTED) und der Protektortyp `CERTIFICATE_OAEP_256` stammen aus diesem Lauf. 67 Pester-Tests gegen Mocks, Quality Gate gruen. Der OS-Sammelblock lief unter 5.1 gegen temporaere Zertifikate im Benutzerspeicher. Nicht geprueft: eine Windows-Instanz (der Lab-Host hat keine; die Bewertung von `-CheckOperatingSystem` und Triple DES, Express, Standard vor 2019 und EKM ist nur durch Mocks belegt), der Remoting-Pfad von `-CheckOperatingSystem` und `Always Encrypted` mit echten Spalten.

## [1.9.258.0] - 2026-12-09

### Korrektur: PreCheck warnt nicht mehr dauerhaft wegen CREATE ANY DATABASE

`Test-sqmDistributedAgMigrationPrerequisite` meldete bei einer Ziel-AG mit mehreren Replikaten immer eine Warnung zu `CREATE ANY DATABASE`, auch nachdem `Repair-sqmDagEndpointAccess` das Recht auf allen Replikaten gesetzt hatte. SQL Server bietet keine Abfrage dafuer, die Warnung liess sich also nie beseitigen. Der Check gilt jetzt als bestanden und nennt, dass das Recht beim Anlegen und durch `Repair-sqmDagEndpointAccess` auf jedem Replikat gesetzt wird.

## [1.9.257.0] - 2026-12-09

### Neu: Distributed AG prueft und bereinigt Endpoint-Rechte und -Ports je Seite

Zwei AGs mit verschiedenen Dienstkonten und verschiedenen Endpoint-Ports (zum Beispiel 5023 alt, 5022 neu) ergaben bisher eine Distributed AG, deren Knoten nie verbindet: Das Tool kannte nur einen Port fuer beide Seiten und vergab `GRANT CONNECT` nur fuer ein einziges Konto auf genau den beiden angegebenen Instanzen.

- `New-sqmDistributedAvailabilityGroup` liest vor dem Anlegen je Seite alle Replikate (Endpoint, Port, Dienstkonto). Ohne Portangabe wird je Seite der tatsaechliche Endpoint-Port in die `LISTENER_URL` geschrieben. Neue Parameter `-PrimaryEndpointPort` und `-SecondaryEndpointPort`. Passt ein angeforderter Port nicht zum Endpoint, bricht die Funktion vor dem Anlegen ab, statt eine nicht funktionierende DAG zu erzeugen.
- Jedes Replikat jeder Seite bekommt Login und `GRANT CONNECT` auf seinem Endpoint fuer die Anmeldekonten aller Replikate der Gegenseite (laeuft ein Dienst als virtuelles Konto oder LocalSystem, wird `DOMAIN\HOST$` genommen). `GRANT CREATE ANY DATABASE` gilt jetzt auf jedem Replikat der Ziel-AG, nicht nur auf der angegebenen Instanz. `-SkipEndpointAccess` schaltet das ab; `-ServiceAccount` wird zusaetzlich vergeben.
- Neu: `Repair-sqmDagEndpointAccess` repariert eine bestehende Konstellation: fehlende CONNECT-Rechte, `CREATE ANY DATABASE` und mit `-DistributedAgName` die Ports der `LISTENER_URL` (per `MODIFY AVAILABILITY GROUP ON` auf beiden Seiten). Unterstuetzt `-WhatIf`; ein Fehler bei einem Konto oder Replikat bricht die uebrigen Schritte nicht ab.
- `Test-sqmDistributedAgMigrationPrerequisite`: Ports je Seite (`-SourceEndpointPort`, `-TargetEndpointPort`). Die Warnung zum Endpoint-Port nennt den tatsaechlichen Port, die CONNECT-Pruefung laeuft ueber alle Replikate und nennt fehlende Konten samt Replikat, ein nicht lesbares Replikat wird gemeldet.

Geprueft: Pester-Tests gegen Mocks (zwei Seiten mit verschiedenen Konten und Ports, 89 gruen) und Windows PowerShell 5.1 Syntaxpruefung. Nicht geprueft: echte Domaenen-Cluster; `CREATE LOGIN ... FROM WINDOWS` fuer Computerkonten setzt die AD-Aufloesung auf dem SQL Server voraus. Rechte, die ueber Gruppen gelten, erkennt der PreCheck nicht und meldet sie als fehlend.

## [1.9.256.0] - 2026-12-09

### Neu: Datums-/Zeitauswahl in der GUI statt Texteingabe

`Show-sqmToolGui` erzeugte fuer `[datetime]`-Parameter ein einfaches Textfeld, bei `Grant-sqmTemporarySysadmin -StartDate` musste das Datum also von Hand im richtigen Format getippt werden. Jetzt erscheint ein Date/Time Picker (Format `yyyy-MM-dd HH:mm`, Kalender zum Aufklappen). Die Checkbox im Picker entscheidet, ob der Parameter uebergeben wird: ohne Haken bleibt er weg (sofortige Vergabe), mit Haken wird der gewaehlte Zeitpunkt als `[datetime]` gebunden. Die Befehlsvorschau zeigt den Wert, Pflicht-Datumsparameter gelten erst mit gesetztem Haken als ausgefuellt. Gilt fuer alle Funktionen mit `[datetime]`-Parameter. Geprueft per Syntaxcheck und Picker-Logik unter PowerShell 5.1; die komplette GUI wurde nicht interaktiv durchgeklickt.

## [1.9.255.0] - 2026-12-08

### Behoben: Distributed AG mit unterschiedlicher Plattenkonfiguration (andere Laufwerksbuchstaben)

Haben Quelle und Ziel andere Laufwerksbuchstaben, ging die Distributed-AG-Migration an drei Stellen schief:

- `Add-sqmDatabaseToDistributedAg` (Manual Seeding) restaurierte ohne `MOVE`. Das schlaegt fehl, sobald das Quellverzeichnis auf dem Ziel nicht existiert. Jetzt liest die Funktion per `RESTORE FILELISTONLY` die Dateien, prueft je Datei, ob das Verzeichnis auf dem Ziel existiert, und verschiebt fehlende Dateien in die Standard-Daten- bzw. Logpfade der Zielinstanz. Gibt es dort keinen Standardpfad, bricht sie mit klarer Meldung ab. Im Ergebnis steht der Schritt "Relocate files".
- `Test-sqmDistributedAgMigrationPrerequisite` meldete fehlende Quellpfade als Warnung, obwohl Autoseed ab SQL Server 2017 in die Standardpfade des Ziels ausweicht. Jetzt gilt der Check als bestanden, wenn die Standardpfade des Ziels existieren, und nennt sie in der Meldung. Unter SQL Server 2016 bleibt es ein Blocker.
- Die Platzpruefung ordnete den Bedarf ueber den Quell-Laufwerksbuchstaben den Zielvolumes zu. Bei anderen Buchstaben fand sie nichts und meldete "genug Platz", ohne zu pruefen. Jetzt wird der Bedarf am tatsaechlichen Zielpfad (Standardpfad bei fehlendem Quellverzeichnis) gemessen, Laufwerke ohne vorhandene Datenbankdatei werden per `xp_fixeddrives` ergaenzt.

Pester-Tests decken PreCheck und MOVE-Restore ab (gegen Mocks, nicht gegen echte Server). Nicht geprueft: Autoseed ueber echte, unterschiedlich konfigurierte Server und Mount-Point-Volumes.

## [1.9.254.0] - 2026-12-08

### Behoben: Distributed-AG-PreCheck blockiert bei leerer Ziel-AG

`Test-sqmDistributedAgMigrationPrerequisite` pruefte "AG gesund" fuer Quelle und Ziel gleich. Eine Ziel-AG ohne Datenbank meldet SQL Server aber nicht als HEALTHY, und genau so soll das Ziel vor dem Anlegen der Distributed AG aussehen (die Datenbanken kommen erst per Seeding ueber die DAG). Der PreCheck, und damit sqmDagManager, zeigte deshalb einen Blocker "AG ist nicht gesund".

Ist die Ziel-AG leer, gilt der Check jetzt als bestanden, mit dem Hinweis, dass der Health-Status dann nicht aussagekraeftig ist. Enthaelt die Ziel-AG Datenbanken, wird weiter auf HEALTHY geprueft; die Quelle wird unveraendert geprueft. Pester-Test deckt beide Faelle ab (nur gegen Mocks, nicht gegen eine echte AG).

## [1.9.253.0] - 2026-12-08

### Behoben: Set-sqmTcpPort laesst dynamische Ports stehen

Nach `Set-sqmTcpPort` meldete der Setup-Report bei benannten Instanzen weiterhin "dynamischer Port, zusaetzlich fest: ...". Zwei Ursachen: Die Idempotenzpruefung verglich nur `TcpPort`. Stand dort schon der Zielwert, endete die Funktion mit `AlreadySet`, ein vorhandenes `TcpDynamicPorts` (`0` oder ein vergebener Port) blieb erhalten. Ausserdem wurde `TcpDynamicPorts` nur unter `IPAll` geleert, nicht in den Eintraegen `IP1`, `IP2` usw., die bei `ListenOnAllIPs=0` gelten.

Jetzt prueft die Funktion `IPAll` und alle `IPn`-Eintraege und meldet `AlreadySet` nur, wenn kein dynamischer Port mehr eingetragen ist. Beim Aendern werden alle gefundenen dynamischen Eintraege geleert. Der Dienst-Neustart bleibt Voraussetzung. Geprueft mit den bestehenden Pester-Tests und per Syntaxcheck; nicht gegen eine echte Named Instance getestet.

## [1.9.252.0] - 2026-12-07

### Neu: Test-sqmNetworkStability

Prueft die Netzwerkstabilitaet zwischen zwei Maschinen. Die Funktion sendet ueber einen einstellbaren Zeitraum (`-Count`, `-IntervalMilliseconds`) ICMP-Echo und TCP-Verbindungsaufbau (Standard Port 1433, mehrere Ports moeglich) und bewertet Paketverlust, Latenz (Min/Avg/Median/P95/Max), Standardabweichung, Jitter und die laengste Folge ausgefallener Messungen. TCP wird zusaetzlich zu ICMP gemessen, weil ICMP oft gefiltert wird; ist nur ICMP blockiert, bleibt es ein Hinweis.

`-CheckMtu` ermittelt die Path-MTU per Ping mit Dont-Fragment (typische Ursache fuer haengende Seeding- und Backup-Kopien ueber VPN). `-SourceComputer` fuehrt die Messung ueber PowerShell-Remoting auf einem anderen Rechner aus, damit sich die Strecke zwischen zwei SQL Server Knoten ohne Anmeldung pruefen laesst. Das Ergebnis hat den Status OK, Warning, Critical oder Error und eine Befundliste; die Schwellen sind per `-MaxLossPercent`, `-MaxAvgLatencyMs`, `-MaxJitterMs` und `-MinMtu` einstellbar.

Geprueft unter Windows PowerShell 5.1 gegen Loopback (stabile Strecke, geschlossener Port, nicht aufloesbarer Name, Pipeline) und mit Pester-Tests. Nicht geprueft: `-SourceComputer` (im Lab ist kein WinRM-Ziel erreichbar) und Messungen ueber ein echtes WAN.

## [1.9.251.0] - 2026-12-05

### Geaendert: Meldungen der Distributed-AG-Funktionen auf Englisch

Die Laufzeitmeldungen der Funktionen rund um Distributed AGs sind jetzt englisch: Schrittmeldungen, Warnungen, Fehlertexte und die Texte im Rueckgabeobjekt (`Error`, `Reasons`, `Differences`). Damit zeigt sqmDagManager, das diese Meldungen durchreicht, durchgehend en-US. Betroffen sind `New-sqmDistributedAvailabilityGroup`, `Add-sqmDatabaseToDistributedAg`, `Invoke-sqmDistributedFailover`, `Invoke-sqmListenerMigrationPrep`, `Complete-sqmListenerMigration`, `Move-sqmAlwaysOnListener`, `Get-sqmDistributedAgHealth` (auch die Kopfzeilen des Berichts), `Get-sqmAlwaysOnFailoverHistory`, `Test-sqmDistributedAgReadiness` und die DAG-Hilfsfunktionen (Commit-LSN-Vergleich, Bereitschaftsgruende). `Test-sqmDistributedAgMigrationPrerequisite` liefert weiter beide Sprachen, die Schrittmeldung nennt jetzt den englischen Pruefnamen.

Unveraendert deutsch bleiben die Hilfetexte (Get-Help), die zweisprachigen Felder (`MessageDe`, `CauseDe` usw.) und die Oberflaeche von `Show-sqmDistributedAgGui`.

Wer Fehlertexte dieser Funktionen per Textvergleich auswertet, muss die Muster anpassen (zum Beispiel `NOT recommended` statt `NICHT empfohlen`).

Geprueft unter Windows PowerShell 5.1: Unit-Tests der DAG-Funktionen (106 gruen), Quality Gate, live gegen eine Distributed AG zwischen zwei SQL Server 2022 Containern (Commit-LSN-Vergleich mit englischen Abweichungstexten) und der GUI-Durchlauf von sqmDagManager, dessen Protokoll keine deutsche Zeile mehr enthaelt.

## [1.9.250.0] - 2026-12-05

### Erweitert: Invoke-sqmDistributedFailover prueft die Commit-LSN beider Seiten

Bisher verliess sich der Failover einer Distributed AG nur auf den Status `SYNCHRONIZED` und fuehrte direkt nach `SET (ROLE = SECONDARY)` das `FORCE_FAILOVER_ALLOW_DATA_LOSS` aus. Jetzt folgt er der Pruefung, die Microsoft dokumentiert:

1. Nach `SYNCHRONIZED` wird gewartet, bis die `last_commit_lsn` jeder Datenbank auf beiden Mitglieds-AGs uebereinstimmt. Klappt das nicht, wird nichts umgeschaltet und auf `ASYNCHRONOUS_COMMIT` zurueckgesetzt.
2. Nach `SET (ROLE = SECONDARY)` wird erneut verglichen. Weicht der Stand ab, wird der alte Primary per `FORCE_FAILOVER_ALLOW_DATA_LOSS` zurueckgeholt (er hat alle Daten, es geht nichts verloren), der Modus auf `ASYNCHRONOUS_COMMIT` gesetzt und abgebrochen.
3. Erst bei gleichem Stand folgt `FORCE_FAILOVER_ALLOW_DATA_LOSS` auf dem Forwarder.

Verglichen wird bewusst `last_commit_lsn` der jeweils lokalen Zeile: `last_hardened_lsn` zeigt auf dem Primary auf das Ende des geschriebenen Log-Blocks und liegt vor dem Forwarder, bis neues Log entsteht. Neuer Parameter `-LsnTimeoutSeconds` (Standard 120). Der Hinweis im Fehlerfall nannte bisher `SET (ROLE = PRIMARY)`, das es fuer eine Distributed AG nicht gibt; er verweist jetzt auf `FORCE_FAILOVER_ALLOW_DATA_LOSS` auf der Seite mit dem neueren Stand.

Geprueft unter Windows PowerShell 5.1: Unit-Tests fuer gleichen Stand, Abweichung vor und nach `SET ROLE` (kein Umschalten, alter Primary zurueck) und den Vergleich selbst. Live gegen eine Distributed AG zwischen zwei SQL Server 2022 Containern (ohne Cluster): Commit-LSN beider Seiten nach Schreiblast gleich, Abweichung bei unterbrochenem Forwarder erkannt, Rueckholung des alten Primary ohne Datenverlust, Forwarder holt danach auf. Nicht pruefbar ohne Cluster: der Gesamtablauf der Funktion, weil eine Distributed AG ohne Cluster nie `SYNCHRONIZED` meldet.

## [1.9.249.0] - 2026-12-05

### Korrektur: Get-sqmDistributedAgHealth lieferte nie einen Bericht

Die DAG-Abfrage verwies auf einen Alias `dag.`, der nie gejoint war. Jeder Aufruf endete daher mit einem SQL-Fehler statt mit einem Bericht. Die Gegenseite (sekundaere Member-AG) wird jetzt per `OUTER APPLY` ermittelt, die LSN-Werte kommen aus `sys.dm_hadr_database_replica_states` (mit `group_id` im Join), der DAG-Synchronisationsstatus wird aus `synchronization_state_desc` abgeleitet. Ausserdem stand im TXT-Bericht bei "DAGs vorhanden" statt der Zahl der Typname von `Measure-Object`, und Zeilen ohne Datenbank (DBNull) wurden als Datenbank mitgezaehlt.

Geprueft live unter Windows PowerShell 5.1 gegen eine Distributed AG zwischen zwei SQL Server 2022 Containern (CLUSTER_TYPE=NONE): auf beiden Instanzen Status OK, TXT- und HTML-Bericht mit korrekter DAG-Anzahl und Datenbankliste. Ein neuer Unit-Test sichert Abfrage und Zaehlung ab.

## [1.9.248.0] - 2026-12-03

### Geaendert: Provider-Inventar laesst die Betriebs-Jobs des bisherigen Betreibers standardmaessig aus

`ProviderInventoryExcludeJobPrefix` ist jetzt im Modul mit dem Jobpraefix des bisherigen Betreibers vorbelegt (siehe `sqmSQLTool.psm1`), statt leer. `Get-sqmProviderInventory` laesst diese Jobs damit ohne weitere Einstellung aus. Aendern wie bisher mit `Set-sqmConfig -ProviderInventoryExcludeJobPrefix` oder im Standort-Profil, `@()` schaltet den Filter ab.

### Erweitert: -HideDatabaseOwner setzt auch alle Job-Owner auf sa

Bisher stand mit `-HideDatabaseOwner` nur bei Datenbanken und bei Jobs des sa-Kontos (SID 0x01) `sa` als Owner, andere Job-Owner blieben sichtbar. Weil die Agent-Jobs seit 1.9.246.0 standardmaessig erfasst werden, gelangten so interne Konten (persoenliche Konten, Dienstkonten) in die Unterlagen fuer Dritte. Jetzt steht mit dem Schalter bei jeder Datenbank und jedem Job `sa`. Der Security-Teil bleibt unveraendert, ihn entfernt der Viewer beim Provider-Export ohnehin.

### Quality Gate: freigegebene Ausnahmen fuer Kundennamen

Fuer die Vorbelegung oben steht ein Kundenkuerzel im Code. Damit das nicht gegen die Untergrenze `CustomerTerms` verstoesst, gibt es den Zeilen-Marker `# sqm-allow-customer-term: <Grund>`. Markierte Zeilen zaehlt die neue Ratsche `CustomerTermExceptions` (Baseline 1); jede weitere Ausnahme verschlechtert sie und braucht eine ausdrueckliche Freigabe. Der Pester-Test "Keine Kundenkennungen im Code" beachtet denselben Marker und prueft das generierte Funktions-Bundle nicht mehr mit.

Geprueft live unter Windows PowerShell 5.1 gegen SQL Server 2025 (Linux-Container) mit einer Datenbank und zwei Jobs im Besitz eines eigens angelegten SQL-Logins: ohne Einstellung fehlt der Job mit dem Praefix; mit `-HideDatabaseOwner` stehen Datenbank- und Job-Owner auf `sa` und der Login-Name kommt weder in der JSON- noch in der HTML-Datei vor; mit `-ExcludeJobPrefix @()` sind beide Jobs wieder da.

## [1.9.247.0] - 2026-12-03

### Korrektur: Provider-Inventar zeigt in der GUI nur noch -SkipAgentJobs

Seit 1.9.246.0 zeigte das GUI-Formular von `Get-sqmProviderInventory` beide Schalter, `IncludeAgentJobs` und `SkipAgentJobs`, was widerspruechlich wirkte (Job-Details sind ja Standard). `-IncludeAgentJobs` ist jetzt mit `[Parameter(DontShow)]` versteckt: alte Aufrufe funktionieren weiter, in Tab-Vervollstaendigung und GUI erscheint er nicht mehr. `Show-sqmToolGui` blendet allgemein Parameter mit `DontShow` aus; das betrifft sonst nur den internen Test-Haken `-OnShown` von `Show-sqmDistributedAgGui`.

Geprueft unter Windows PowerShell 5.1: Die Filterlogik der GUI blendet bei `Get-sqmProviderInventory` nur `IncludeAgentJobs` aus, `SkipAgentJobs` bleibt sichtbar, `-IncludeAgentJobs` ist weiter aufrufbar. Ein neuer Unit-Test sichert das ab.

## [1.9.246.0] - 2026-12-03

### Erweitert: Invoke-sqmSetupReport zeigt den TCP-Port und warnt bei dynamischem Port

Neue Zeile "TCP-Port" im Block "Server-Level Features", neben dem SQL Browser. Gelesen wird die Netzwerkkonfiguration der Instanz aus `sys.dm_server_registry` (SuperSocketNetLib\Tcp) ueber die bestehende SQL-Verbindung, ohne WinRM. Bewertet werden `IPAll` oder, wenn `ListenOnAllIPs` aus ist, die aktiven und eingeschalteten einzelnen IPs.

- Fester Port: gruen, z.B. "OK: fester Port 1433 (alle IPs)".
- Dynamischer Port (auch noch nicht vergeben, `TcpDynamicPorts = 0`): orange mit Warnung, dass sich der Port nach einem Neustart aendern kann und Clients/Firewall dann den SQL Browser brauchen. Zusaetzlich `Write-Warning` und ein WARNING-Eintrag im Log.
- TCP/IP deaktiviert: Warnung.
- Konfiguration nicht lesbar (SQL Server unter Linux, fehlendes VIEW SERVER STATE): "Nicht ermittelbar" mit dem Port der aktuellen Verbindung.

Die Bewertung steckt im neuen privaten Helfer `Get-sqmSqlTcpPortStatus`.

### Erweitert: Get-sqmProviderInventory sammelt Agent-Jobs standardmaessig und kann Jobs per Namensanfang auslassen

- **Agent-Jobs standardmaessig:** Die Job-Details (Name, Owner, Zeitplan, letzter Lauf, externe Referenzen) werden jetzt immer gesammelt. `-IncludeAgentJobs` bleibt fuer bestehende Aufrufe erhalten. Abschalten mit dem neuen Schalter `-SkipAgentJobs` oder mit `-IncludeAgentJobs:$false`; dann wird wie bisher nur die Anzahl erfasst.
- **Jobs auslassen:** Neuer Parameter `-ExcludeJobPrefix`. Agent-Jobs, deren Name mit einem der Praefixe beginnt (ohne Beachtung von Gross-/Kleinschreibung), fehlen in der Jobliste und in der Jobanzahl. Die Praefixe selbst stehen nicht in der Ausgabedatei. Ohne Parameter gilt der neue Konfigurationsschluessel `ProviderInventoryExcludeJobPrefix` (Standard leer = alle Jobs), zu setzen mit `Set-sqmConfig -ProviderInventoryExcludeJobPrefix 'PRAEFIX_'` oder im Standort-Profil unter `Config`. `-ExcludeJobPrefix @()` schaltet den Filter fuer einen Lauf ab, `Set-sqmConfig -ProviderInventoryExcludeJobPrefix @()` dauerhaft.

Geprueft: 7 neue Unit-Tests fuer die Port-Bewertung (fest, dynamisch, dynamisch noch nicht vergeben, einzelne IPs, TCP aus, fest und dynamisch zugleich, keine Registry-Zeilen), 2 fuer den Konfigurationsschluessel, 2 fuer die neuen Inventar-Parameter. Live unter Windows PowerShell 5.1 gegen SQL Server 2025 (Linux-Container): Setup-Report mit der Port-Zeile (Rueckfall auf den Verbindungsport, weil Linux keine Registry-Werte liefert); Provider-Inventar mit vier Testjobs ohne Filter, mit Praefix aus der Konfiguration (Gross- und Kleinschreibung), mit zwei Praefixen per Parameter, mit leerem Parameter gegen die Konfiguration, mit `-SkipAgentJobs`, `-IncludeAgentJobs:$false` und dem alten `-IncludeAgentJobs`. Nicht live geprueft: die Port-Bewertung gegen eine echte Windows-Instanz mit festem und mit dynamischem Port (DEV01 war nicht erreichbar); das Registry-Layout ist nur ueber die Unit-Tests abgedeckt.

## [1.9.245.0] - 2026-12-03

### Schneller: Modulimport und GUI-Start

Der Import dauerte vor allem wegen der rund 250 Funktionsdateien lange, die einzeln per Dot-Sourcing geladen wurden: jede Datei wird fuer sich vorbereitet und vom Virenscanner geprueft. Gemessen unter Windows PowerShell 5.1 (dbatools bereits geladen): 4,4 s warm, bis 12 s kalt.

- **Funktions-Bundle:** Beim Import werden alle Dateien aus `Private\` und `Public\` zu `sqmSQLTool.bundle.ps1` im Modulordner zusammengefasst und von dort in einem Schritt geladen. Import danach 1,5 s statt 4,4 s. Die erste Zeile des Bundles traegt einen Fingerabdruck (Pfad, Groesse, Aenderungszeit aller Quelldateien); aendert sich eine Datei, wird das Bundle beim naechsten Import neu gebaut. Kann der Modulordner nicht beschrieben werden (z.B. unter `Program Files` ohne Adminrechte, bevor das Bundle einmal gebaut ist), wird wie bisher Datei fuer Datei geladen. Ebenso unter der Ausfuehrungsrichtlinie `AllSigned` (das Bundle ist nicht signiert) und mit `$env:SQMSQLTOOL_NO_BUNDLE = '1'` (Fehlersuche mit den echten Dateinamen im Stacktrace). `Install.ps1` importiert nach der Installation elevated und baut das Bundle damit gleich mit.
- **GUI:** `Show-sqmToolGui` holte jede der 224 Funktionen mit einem eigenen `Get-Command`-Aufruf (1,5 s), jetzt aus der Exporttabelle des Moduls (wenige Millisekunden). Synopsis und Beschreibung fuer Suche und Anzeige liest der neue private Helfer `Get-sqmGuiHelpContent` aus der Quelldatei der Funktion. Fenster bis sichtbar: 4,8 s statt 6,5 s mit Einzelladung.
- Funktionen, die Begleitdateien brauchen (`Get-sqmString`, `New-sqmOlaMaintenanceJobs`, `Invoke-sqmSignModule`, `Show-sqmToolGui`), finden sie jetzt ueber die Modulwurzel statt ueber `$PSScriptRoot`, das im Bundle auf einen anderen Ordner zeigt.
- Pester-Tests laden das Modul ohne Bundle, sonst laege die Code Coverage bei 0 (die Breakpoints sitzen in `Public\*.ps1`).

Geprueft unter Windows PowerShell 5.1: Bundle- und Einzelladung liefern dieselben 224 Exporte, dieselbe `Get-Help`-Synopsis und Parameterzahl fuer jede Funktion, denselben GUI-Suchindex und dieselben Strings. Neubau nach einer geaenderten Datei, Rueckfall bei schreibgeschuetztem Modulordner (kein Bundle, keine Temp-Datei uebrig), echter GUI-Start bis zum sichtbaren Fenster. Nicht geprueft: Import von einer UNC-Freigabe unter `RemoteSigned` (dort sollte ein Ladefehler des Bundles auf Einzelladung zurueckfallen), Import unter `AllSigned`.

## [1.9.244.0] - 2026-12-01

### Neue Funktion: Restore-sqmTableFromBackup holt einzelne Tabellen aus dem Backup

SQL Server kann keine einzelne Tabelle aus einem Backup wiederherstellen. Bisher hiess das: Kopie der Datenbank von Hand restoren, Tabelle umkopieren, Kopie loeschen. `Restore-sqmTableFromBackup` macht das in einem Aufruf: Backup-Kette fuer den gewuenschten Zeitpunkt ermitteln (aus der msdb, bei AlwaysOn ueber alle Replikate, oder aus `-BackupPath`), als temporaere Kopie `<Datenbank>_sqmTR_<Zeitstempel>` auf derselben Instanz wiederherstellen (mit `STOPAT` bei `-RestoreTime`), jede Tabelle per `SELECT INTO` als `<Tabelle>_restore_<yyyyMMdd>` in die Zieldatenbank kopieren und die Kopie wieder loeschen. Die Originaltabelle wird nie angefasst.

```powershell
Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table dbo.Orders, dbo.OrderLines `
    -RestoreTime '2026-11-30 07:45' -IncludeIndexes
```

- **Partial Restore:** Bei Recovery-Modell FULL/BULK_LOGGED und mehreren Filegroups werden nur PRIMARY und die Filegroups der Tabellen restauriert (`RESTORE ... WITH PARTIAL`), das spart Zeit und Platz. Die Filegroups kommen aus der aktuellen Datenbank; fehlt eine Tabelle dort (gedroppt), wird voll restauriert. Unter SIMPLE verlangt SQL Server alle Filegroups, dann ebenfalls voll. Schlaegt der Partial Restore fehl, folgt automatisch der volle. `-NoPartialRestore` erzwingt den vollen Restore.
- **Alles, was SQL Server restauriert:** komprimierte, gestreifte und angehaengte Backup-Sets, Backup-Verschluesselung, TDE (die Instanz hat das Zertifikat), URL-Backups.
- **Sicherheit:** Eine vorhandene Zieltabelle wird nie ueberschrieben, ausser sie wurde von dieser Funktion angelegt (Extended Property `sqmTableRestore`) und `-Force` ist gesetzt. Vor dem Loeschen der Kopie wird geprueft, dass keine ihrer Dateien von einer anderen Datenbank benutzt wird; sonst bleibt sie stehen und es gibt eine Warnung. Vor dem Restore wird der freie Platz je Laufwerk gegen die Dateigroessen aus dem Backup geprueft (`-SkipSpaceCheck`).
- **Optionen:** `-TargetDatabase`, `-TargetSchema`, `-Suffix` (Datumsformat in `{}`), `-IncludeIndexes` (Primaerschluessel, Unique Constraints, Rowstore-Indizes inkl. Filter und INCLUDE), `-DataPath`/`-LogPath` fuer die Kopie, `-KeepCopy`, `-SqlCredential`, `-WhatIf` zeigt Kette, Restore-Art und Zielnamen ohne Restore.
- **Nicht kopiert:** Fremdschluessel, Check- und Default-Constraints, Trigger, Rechte, Columnstore-/XML-/Spatial-Indizes. Berechnete Spalten werden zu normalen Spalten mit ihren Werten.

Der private Helfer `Get-sqmRestoreChainFromReplica` hat dafuer den optionalen Parameter `-RestoreTime` bekommen (Full und Diff vor dem Zeitpunkt, Logs bis einschliesslich des Logs, das ihn enthaelt). Ohne den Parameter ist das Verhalten fuer `Invoke-sqmRestoreDatabase` unveraendert.

Geprueft: 9 neue Unit-Tests fuer die Funktion und 2 fuer den Helfer, alle Tests der beiden Dateien und die Vertrags- und Restore-Tests gruen. Live unter Windows PowerShell 5.1 gegen DEV01 (SQL 2022) mit einer Testdatenbank aus drei Filegroups, Kette aus gestreiftem komprimiertem Full, Diff und drei Logs: neuester Stand als Partial Restore (PRIMARY + FG_A, 64-MB-Filegroup ausgelassen) mit Diff und Logs, 503 Zeilen, PK/Unique/gefilterter Index angelegt; Zeitpunkt vor einem DELETE und einem DROP TABLE liefert 1003 Zeilen und die gedroppte Tabelle mit 50 Zeilen (voller Restore); Tabellenname mit `]`; zweiter Lauf ohne `-Force` abgelehnt, mit `-Force` ersetzt; fremde Tabelle als Ziel abgelehnt; `-BackupPath` mit Ordner, `-WhatIf` und andere Zieldatenbank; unbekannte Tabelle und fehlendes Schema als Fehler. TDE-Datenbank (SIMPLE, komprimiertes Backup) restauriert, mit Hinweis auf den tatsaechlichen Stand. Nach jedem Lauf keine Kopie uebrig, die Originaldatenbank unveraendert. Nicht geprueft: AlwaysOn (Arbeit auf der Primary), der automatische Wechsel von Partial auf Voll nach einem Fehler, URL-Backups, SQL Server vor 2017 (Platzpruefung ueber `xp_fixeddrives`).

## [1.9.243.0] - 2026-11-30

### Erweitert: Get-sqmProviderInventory kann den Datenbankeigentuemer verbergen (-HideDatabaseOwner)

Neuer Schalter `-HideDatabaseOwner`. Mit ihm steht bei jeder Datenbank `sa` als Owner, der echte Eigentuemer erscheint nicht im Inventar. Grund: Ist das sa-Konto umbenannt, soll der neue Name nicht in Unterlagen fuer Dritte auftauchen. Damit der Name nicht ueber die Agent-Jobs durchsickert, werden mit `-IncludeAgentJobs` auch Job-Owner mit der SID 0x01 (das sa-Konto) als `sa` ausgegeben; andere Job-Owner bleiben unveraendert. Der Security-Teil (Logins, Benutzer) wird nicht veraendert, er geht ohnehin nicht an den Provider. In den JSON-Daten steht der Schalter unter `options.hide_database_owner`.

### Erweitert: Grant-sqmTemporarySysadmin kann die eigene Domaene voranstellen (-AddCurrentDomain)

Neuer Schalter `-AddCurrentDomain`. Enthaelt `-Login` keine Domaene (kein `\` und kein `@`), wird die Domaene des aufrufenden Benutzers (`$env:USERDOMAIN`) vorangestellt: aus `u.maier` wird `DOMAENE\u.maier`. Der Anwender muss die Domaene nicht selbst eintippen. Logins mit Domaene oder als UPN bleiben unveraendert. Ist der Aufrufer lokal angemeldet, erscheint eine Warnung, dass der Computername vorangestellt wird. Die Umsetzung wird im Modul-Log protokolliert; Vergabe, Jobnamen und Entzugs-Job verwenden den vollstaendigen Namen. Hinweis: Mit dem Schalter wird immer der Windows-Login vergeben, nicht ein gleichnamiger SQL-Login.

Geprueft: 4 neue Unit-Tests (Parameter und SQL von `-HideDatabaseOwner`; Domaene vorangestellt, auch im Entzugs-Job; Login mit Domaene oder UPN unveraendert; ohne Schalter unveraendert), alle 60 Tests der beiden Dateien gruen. Live unter Windows PowerShell 5.1 gegen DEV01: die geaenderten Abfragen liefern ohne Schalter 19 Datenbanken mit Owner `dev` und 2 mit `sa`, mit Schalter alle 21 mit `sa`; Job-Owner `dev` bleiben, sa-Jobs bleiben `sa`. `Grant-sqmTemporarySysadmin -Login u.test -AddCurrentDomain -WhatIf` ergibt `DEV03\u.test` mit Warnung (lokales Konto), `OTHER\u.test` bleibt unveraendert. Nicht geprueft: ein vollstaendiger Inventar-Lauf mit HTML (im Testlauf ohne Adminrechte scheitert der Energieplan, daher keine Datei), ein tatsaechlich umbenanntes sa-Konto und eine echte Domaenenanmeldung (Labor ohne Domaene).

## [1.9.242.0] - 2026-11-27

### Erweitert: Get-sqmProviderInventory scannt bei AlwaysOn alle Knoten in einem Lauf

Neuer Parameter `-AllReplicas` (bool, Standard `$true`). Er wirkt nur, wenn eine gescannte Instanz Teil einer Availability Group ist: Die Hosts aller Partnerreplikate werden im selben Lauf mitgescannt, jeder mit einer eigenen HTML-Datei. Die Host-Daten (Betriebssystem, Hardware, Volumes, Platten, Dienste, Hotfix, Energieplan, Windows-Version aus der Registry) liest der Scan auf einem Partnerknoten remote per CIM-Session (WSMan, bei Fehler DCOM; die Registry ueber `StdRegProv`, der FQDN aus der Sicht des Knotens). Auf dem Partnerhost werden alle laufenden SQL-Instanzen gescannt; ist der Host per CIM nicht erreichbar, wird der Replikatname direkt verwendet. Weitere AGs, die erst auf einem Partnerknoten auftauchen, werden ebenfalls verfolgt, jeder Host nur einmal.

Ein Partnerknoten mit Fehler (zum Beispiel keine Adminrechte, WinRM/DCOM gesperrt) bekommt keine Datei, die anderen Knoten sind davon nicht betroffen. Die Funktion liefert jetzt ein Ergebnisobjekt je Knoten. `-AllReplicas $false` scannt nur den eigenen Rechner. Die JSON-Daten haben das neue Feld `scanned_from` (der Rechner, auf dem der Scan lief). Der letzte Hotfix kommt jetzt lokal wie remote aus `Win32_QuickFixEngineering` statt aus `Get-HotFix`.

Geprueft: 5 neue Unit-Tests (Parameter-Standard, Partner-Hosts ohne lokales Replikat, Ausschluss ohne Domain-Suffix und Gross-/Kleinschreibung, mehrere AGs je Host, ohne AlwaysOn), alle 17 Tests der Datei gruen. Live unter Windows PowerShell 5.1 an einer AG ohne Cluster aus zwei SQL-2022-Containern, Scan auf dem Sekundaerknoten: Partnerknoten nicht aufloesbar ergibt eine HTML fuer den eigenen Knoten und fuer den Partner zwei Fehler ohne Datei; mit dem Partnernamen auf diesen Rechner umgeleitet (echte CIM-Session ueber WSMan auf 127.0.0.1, SQL auf den Primary-Container) entstehen zwei HTML-Dateien, der Partner mit AgDb1/AgDb2 als PRIMARY und vollstaendigen Host-Daten; `-AllReplicas $false` liefert nur eine Datei. Nicht geprueft: ein echtes Windows-AG-Paar (Remote-CIM auf einen anderen Rechner, Adminrechte dort, AG auf Failover-Cluster-Instanzen). Der Energieplan war im nicht-administrativen Testlauf simuliert.

## [1.9.241.0] - 2026-11-27

### Behoben: Get-sqmProviderInventory liefert auf einem AlwaysOn-Sekundaerknoten wieder eine HTML-Datei

Auf einem sekundaeren Replikat sind die Datenbanken der Availability Group nicht zugreifbar (ohne lesbaren Sekundaerknoten). Der Scan je Datenbank (belegter Platz, Benutzer, Rollen, Rechte, Cross-DB-Referenzen) scheiterte dort, das galt seit 1.9.240.0 als Fehler und es entstand keine HTML-Datei. Jetzt fragt der Scan die lokale Rolle je Datenbank ab (`sys.dm_hadr_database_replica_states`). Sekundaere Datenbanken werden nicht geoeffnet und nicht als Fehler gezaehlt, sondern markiert: neue Felder `ag_name`, `ag_role` (PRIMARY/SECONDARY) und `is_secondary` je Datenbank. Im Viewer zeigt der Tab 'Datenbanken' die Spalten 'AG-Rolle' und 'Sekundaer-DB' ("ja (nicht gescannt)"). Groesse der Dateien, Status, Recovery-Modell und Backup-Historie stehen weiter drin. Belegter Platz, Tabellen und die Security-Daten dieser Datenbanken liefert der Scan des Primary.

Geprueft live unter Windows PowerShell 5.1 an einer echten AG ohne Cluster (CLUSTER_TYPE = NONE, zwei SQL-2022-Container, Sekundaerknoten ohne Lesezugriff): Version 1.9.240.0 brach auf dem Sekundaerknoten mit 2 Fehlern ohne HTML ab, die neue Version schreibt die HTML mit 0 Fehlern, AgDb1/AgDb2 als SECONDARY markiert, die lokale Datenbank normal gescannt; auf dem Primary alle Datenbanken mit PRIMARY und belegtem Platz. Der Datenbanken-Tab im Viewer ist im Browser (Edge headless) geprueft. Nicht geprueft: AG auf einem Windows-Failover-Cluster und ein lesbarer Sekundaerknoten (wird ebenfalls nur markiert, nicht gescannt).

## [1.9.240.0] - 2026-11-27

### Geaendert: Get-sqmProviderInventory schreibt bei Fehlern keine HTML-Datei mehr

Bisher entstand die HTML-Datei auch dann, wenn Abschnitte nicht lesbar waren oder eine Instanz nicht erreichbar war; die Fehler standen nur im Viewer auf dem Tab 'Pruefbericht'. So konnte ein unvollstaendiges Inventar unbemerkt an den Provider gehen. Jetzt gilt: sobald ein Fehler auftritt (Abschnitt nicht lesbar, Instanz nicht erreichbar, keine Instanz gefunden), wird keine HTML-Datei und auch keine JSON-Datei (`-SaveJson`) geschrieben. Jeder Fehler erscheint als Warnung in der Konsole, danach folgt ein nicht abbrechender Fehler ("No HTML file written"). Das Rueckgabeobjekt hat `HtmlFile = $null` und `ErrorCount` > 0. `-ErrorAction Stop` des Aufrufers macht daraus einen abbrechenden Fehler.

Zu beachten: Ohne lokale Administratorrechte scheitern Teile der OS-Daten (zum Beispiel der Energieplan). Der Scan liefert dann keine HTML-Datei mehr, er muss als Administrator laufen.

Geprueft: neuer Unit-Test (nicht erreichbare Instanz: keine Datei, kein Oeffnen, Fehlermeldung), alle 12 Tests der Datei gruen. Live unter Windows PowerShell 5.1: nicht erreichbare Instanz und Lauf ohne Instanz liefern keine Datei; Scan von DEV01 (21 Datenbanken) ohne Fehler schreibt HTML und JSON wie bisher (Energieplan im nicht-administrativen Testlauf simuliert).

## [1.9.239.0] - 2026-11-25

### Erweitert: Rollenname der Discovery-Konten je Produkt vorbelegt und konfigurierbar

Im Feld `RoleName` (GUI, `Install-sqmDiscoveryRole`) steht jetzt je nach gewaehltem Produkt der Standardname: `SNOWDISCO` bei ServiceNow, `Qualis_Scan` bei Qualys, `SCOM_HealthService` bei SCOM (vorher `SnowDisco` und `SCOM_Scan`). Das Feld bleibt aenderbar: ein von Hand geaenderter Name bleibt beim Produktwechsel stehen, nur ein leeres Feld oder der zuletzt vorbelegte Name wird ersetzt. Ohne Produktauswahl gilt wie in der Funktion ServiceNow.

Die drei Namen sind konfigurierbar, in der `config.json` des Moduls: `Set-sqmConfig -DiscoveryRoleNameServiceNow`, `-DiscoveryRoleNameQualys`, `-DiscoveryRoleNameSCOM` (leer ist nicht erlaubt, `[` und `]` auch nicht). Die Namen kommen an einer Stelle (`Get-sqmDiscoveryProductList`) und gelten damit auch fuer die Namenserkennung des Produkts, die Rechtepruefung in `Test-sqmDiscoveryAccess` und die Tab-Vervollstaendigung von `-RoleName`.

Achtung bei bestehenden Einrichtungen: Wer ein SCOM-Konto mit der Rolle `SCOM_Scan` eingerichtet hat, bekommt von `Test-sqmDiscoveryAccess` ohne `-ServerRole 'SCOM_Scan'` einen Befund (Standardrolle nicht gefunden), und `Install-sqmDiscoveryRole` legt `SCOM_HealthService` zusaetzlich an. Die alte Rolle bleibt bestehen. Den alten Namen kann man mit `Set-sqmConfig -DiscoveryRoleNameSCOM SCOM_Scan` beibehalten. Bei `SnowDisco` zu `SNOWDISCO` ist nichts zu tun, solange die Instanz eine case-insensitive Collation hat.

### Geaendert: Modul-Update erstellt kein Backup mehr

Bei einem Update auf eine neue Version (`Update-sqmModule`, GitHub-Release, UNC, LocalDir) wurde bisher eine Kopie des Modulordners nach `%TEMP%\sqmSQLTool_Backup_<Zeitstempel>` angelegt. Das entfaellt. Der Parameter `-Backup` ist aus `Update-sqmModule`, `Update-sqmFromGitHub` und `Copy-sqmModuleFiles` entfernt. Bei Versionsordnern (Install-Module) bleibt die alte Version wie bisher neben der neuen liegen.

Geprueft: 5 neue Unit-Tests (Standardnamen, Konfigurationswert und leerer Wert, Set-sqmConfig-Parameter, kein -Backup-Parameter, Copy ohne Sicherungsordner), alle 77 Tests der Datei gruen, Parser unter Windows PowerShell 5.1 ohne Fehler. Die GUI-Vorbelegung ist nicht im geoeffneten Fenster geprueft.

## [1.9.238.0] - 2026-11-25

### Erweitert: Discovery-Konto wird auf einer AlwaysOn-Gruppe automatisch auf allen Replikaten eingerichtet

Bisher wirkten `Install-sqmDiscoveryRole`, `Set-sqmDiscoveryWmiAccess` und `Test-sqmDiscoveryAccess` nur auf die angegebene Instanz. Wurde ein AlwaysOn-Knoten oder der Listener uebergeben, bekam nur der aktuelle Primary Login, Rolle und Rechte; der Sekundaerknoten blieb ohne Konto und die Discovery scheiterte nach einem Failover.

Jetzt wird ein Knoten oder Listener ueber `sys.availability_replicas` auf alle Replikate seiner Gruppe erweitert (privater Helfer `Resolve-sqmDiscoveryReplicaInstance`). Bei einem Listener zaehlen nur die Replikate seiner Gruppe, bei einem Knoten alle Gruppen dieser Instanz. Rolle, Login, Rechte, WMI/DCOM-Schritt und automatische Pruefung laufen je Replikat, das Ergebnis hat eine Zeile je Replikat. Ohne HADR, bei einer Abfrage, die scheitert, oder mit dem neuen Schalter `-SingleNode` bleibt es bei der angegebenen Instanz. Ein nicht erreichbares Replikat ist eine Fehlerzeile (mit `-ContinueOnError` laufen die anderen weiter).

- `Install-sqmDiscoveryRole`, `Test-sqmDiscoveryAccess`: Erweiterung automatisch, `-SingleNode` schaltet sie ab. Die Pruefung innerhalb von Install laeuft je Replikat mit `-SingleNode`, damit nicht doppelt erweitert wird.
- `Set-sqmDiscoveryWmiAccess`: neue Parameter `-SqlInstance` (Knoten oder Listener) und `-SqlCredential`; die Hosts aller Replikate werden behandelt. `-ComputerName` bleibt unveraendert (nur die genannten Hosts).

Geprueft: 7 neue Unit-Tests (Listener, Knoten mit mehreren Gruppen, -SingleNode/kein HADR/Abfragefehler, Install ueber Listener mit WMI je Knoten, Set-Wmi, Test), alle 72 Tests der Datei gruen. Nicht live geprueft: eine echte AG (im Lab gibt es kein WSFC-Paar), ebenso eine AG auf Failover-Cluster-Instanzen (dort ist der Replikatname der FCI-Netzwerkname, die WMI-Rechte brauchen die physischen Knoten).

## [1.9.237.0] - 2026-11-23

### Erweitert: Get-sqmProviderInventory erkennt bei einem Host-Namen automatisch alle Instanzen

Bisher erkannte die Funktion alle Instanzen nur auf dem lokalen Rechner. Bei `-SqlInstance SQL01` wurde nur die Standardinstanz von SQL01 verbunden, benannte Instanzen auf demselben Host fehlten. Jetzt liefert ein reiner Host-Name alle laufenden SQL-Instanzen dieses Hosts: Die Dienstliste wird per CIM gelesen (lokal direkt, remote ueber WSMan, bei Fehler ueber DCOM, mit der Windows-Identitaet des Aufrufers; `-SqlCredential` ist ein SQL-Login und wird dafuer nicht verwendet) und jede Instanz wird gescannt. `HOST\INST` und `HOST,Port` gelten weiter als genau diese Instanz. Ist der Host per CIM nicht erreichbar, gibt es eine Warnung und der Name wird wie angegeben als Standardinstanz verwendet; hat der Name keinen SQL-Dienst (AG-Listener, FCI-Name), wird er ebenfalls wie angegeben verbunden. Gestoppte Instanzen werden mit Warnung uebersprungen. Die Erkennung steckt in der privaten Funktion `Get-sqmProviderInventoryHostInstance`.

Korrigiert: `DatabaseCount` im Ausgabeobjekt zaehlte bei einer nicht erreichbaren Instanz einen Phantomeintrag mit; es zaehlen jetzt nur verbundene Instanzen.

Hinweis: Betriebssystem- und Hardwaredaten stammen weiterhin vom Rechner, auf dem die Funktion laeuft, nicht vom Remote-Host. Bei einem eingeschraenkten SQL-Login (ohne Zugriff auf die einzelnen Datenbanken) stehen die Server-Daten im Ergebnis, die Datenbanken fehlen oder sind leer; die Ursache steht je Datenbank im Tab "Pruefbericht".

Geprueft: 5 neue Unit-Tests (alle Instanzen, gestoppte uebersprungen, WSMan-nach-DCOM-Rueckfall, Host nicht erreichbar, Listener ohne SQL-Dienst, lokal ohne Session), Quality Gate; live von DEV03 gegen DEV01: Instanz per CIM gefunden, 21 Datenbanken gescannt. Nicht live geprueft: ein Remote-Host mit mehreren Instanzen.

## [1.9.236.0] - 2026-11-19

### Erweitert: Install-sqmDiscoveryRole prueft nach dem Setzen automatisch

Nach den SQL-Rechten und (bei ServiceNow) der WMI/DCOM-Seite ruft `Install-sqmDiscoveryRole` jetzt `Test-sqmDiscoveryAccess` fuer das Konto auf, mit der Rolle und dem Produkt dieses Laufs, der Stufe Full und, wenn der WMI-Schritt lief, mit `-CheckWmi`. Das Ergebnis steht im Ausgabeobjekt: `VerifyStatus`, `VerifyLevel`, `VerifyFindings` und das vollstaendige Pruefobjekt in `Verification`. Verfehlt die Pruefung die Stufe oder meldet sie einen Fehler, wird der Status `Warnung` und die Befunde stehen in `Warnings`; die gesetzten Rechte bleiben unveraendert. Ein reiner Hinweis (zum Beispiel "Remote Registry ist gestoppt") bei erfuellter Stufe laesst den Status auf `OK`. `-SkipVerification` schaltet die Pruefung ab; ohne `-LoginName` gibt es nichts zu pruefen. `Set-sqmDiscoveryWmiAccess` liest den Zustand nach einer Aenderung immer frisch und meldet daraus Status und Ok, braucht also keine zweite Pruefung.

`Test-sqmDiscoveryAccess` hat dafuer den neuen Parameter `-Product` (ServiceNow, Qualys, SCOM): Die Rolle wird dann auch bei einem freien Rollennamen gegen die Rechte dieses Produkts verglichen. Ohne `-Product` gilt wie bisher der Standardname (SnowDisco, Qualis_Scan, SCOM_Scan).

Geprueft: 9 neue Unit-Tests (Aufruf mit Rolle, Produkt, Stufe und -CheckWmi, Reihenfolge nach den Rechten, Qualys ohne CheckWmi, freier Rollenname, Skip und ohne Login, Befund, reiner Hinweis, Fehler der Pruefung selbst, `-Product` im Test), Quality Gate OK; live auf SQL Server 2025: Qualys und SCOM melden Pruefung OK auf Stufe Full, bei ServiceNow mit einem SQL-Login erscheint der WMI-Fehler als Befund und Status Warnung. Nicht live geprueft: der Erfolgsfall mit Domaenenkonto und WMI.

## [1.9.235.0] - 2026-11-19

### Erweitert: Install-sqmDiscoveryRole setzt bei ServiceNow die WMI/DCOM-Seite gleich mit; Einrichten und Pruefen suchen das Konto gleich

Beim Kundenlauf mussten drei Befehle nacheinander laufen (WMI, Rolle, Pruefung) und die Pruefung fand ein Konto ohne Domaene nicht, das die Einrichtung angelegt hatte. Beides ist jetzt einheitlich.

`Install-sqmDiscoveryRole` ruft bei ServiceNow nach den SQL-Rechten `Set-sqmDiscoveryWmiAccess -Mode Apply` fuer den Host der Instanz auf (neu: `-Wmi Auto|Apply|Skip`, Standard `Auto` = ServiceNow ja, Qualys und SCOM nein; `-Wmi Apply` erzwingt es fuer jedes Produkt, `-Wmi Skip` schaltet es ab; `-WmiCredential` fuer einen entfernten Host). Das Ergebnis steht in `WmiStatus` und `WmiMessage`. Ein Fehler bei WMI (zum Beispiel fehlende lokale Administratorrechte) nimmt die schon gesetzten SQL-Rechte nicht zurueck: Der Status ist `Warnung`, die Meldung nennt den Befehl fuer den manuellen Aufruf. Ohne `-LoginName` gibt es kein Konto und der Schritt wird uebersprungen. Bei einer Availability Group gilt der Host des angegebenen Namens, die Rechte muessen je Knoten gesetzt werden.

Die Suche nach einem Konto ohne Domaene (`svc_x` oder `svc_x@corp.local`) ist jetzt eine gemeinsame Funktion fuer `Install-sqmDiscoveryRole` und `Test-sqmDiscoveryAccess`: zuerst genau dieser Name auf dem Server, sonst genau ein Login der Form `DOMAIN\svc_x`, sonst die Aufloesung auf dem ausfuehrenden Rechner. Mehrere Treffer (`A\svc_x`, `B\svc_x`) fuehren zu einem Abbruch bei der Einrichtung und zu einem Befund in der Pruefung, es wird nicht geraten. Dadurch legt die Einrichtung kein zweites Login an, wenn der Server die Domaene des Kontos anders kennt als der ausfuehrende Rechner.

Geprueft: 7 neue Unit-Tests (WMI-Standard, Apply, Skip, WMI-Fehler, ohne Login, Suche auf dem Server, mehrdeutiger Name), Quality Gate OK; live auf SQL Server 2025 der Fehlerpfad (ein SQL-Login ist kein Windows-Konto: SQL-Rechte gesetzt, Status Warnung, WmiStatus Error) und die Pruefung mit einem Namen mit Leerzeichen am Ende. Nicht live geprueft: der erfolgreiche WMI-Aufruf aus der Einrichtung heraus (braucht ein Domaenenkonto und lokale Administratorrechte; `Set-sqmDiscoveryWmiAccess` selbst lief beim Kunden mit Status OK).

## [1.9.234.0] - 2026-11-19

### Behoben: Test-sqmDiscoveryAccess - "Login existiert nicht" bei einem Konto ohne Domaene

Auf einem Kundenserver legte `Install-sqmDiscoveryRole -LoginName SVCDPSNOWDISCO` das Login korrekt als `DOMAIN\SVCDPSNOWDISCO` an (seit 1.9.232.0). Danach meldete `Test-sqmDiscoveryAccess -LoginName SVCDPSNOWDISCO` "Login existiert nicht", Rollenmitgliedschaft und Rechte erschienen leer und der Status war Fehler, weil die Pruefung den Namen woertlich suchte. Jetzt wird ein Name ohne Domaene (`svc_x`) je Instanz zuerst auf dem Server gesucht (genau dieser Name, sonst genau ein Login der Form `DOMAIN\svc_x`) und erst danach auf dem ausfuehrenden Rechner als Windows-Konto aufgeloest; der aufgeloeste Name steht in `LoginName` und wird auch fuer die WMI-Pruefung benutzt. Gibt es mehrere Treffer (`A\svc_x`, `B\svc_x`), wird nicht geraten, sondern ein Befund "nicht eindeutig" gemeldet. Leerzeichen am Rand des Namens werden abgeschnitten.

Geprueft: 3 neue Unit-Tests (Fund auf dem Server, Aufloesung auf dem Rechner, mehrdeutiger Name), Quality Gate OK. Nicht live geprueft: der Aufruf gegen einen Server mit Domaenenkonto (das Labor hat keine Domaene); der Fehler wurde aus der Ausgabe des Kundenlaufs nachvollzogen.

## [1.9.233.0] - 2026-11-19

### Erweitert: Install-sqmDiscoveryRole fuer ServiceNow, Qualys und SCOM, mit Pruefung von Policy-Based Management

Die Rolle fuer das ServiceNow-Konto reichte fuer Qualys und SCOM nicht aus. Gemessen auf SQL Server 2025: Ein Login mit den ServiceNow-Rechten besteht die sieben Pruefabfragen aus dem Qualys-Dokument, wird aber bei `sys.traces`, `sys.sysaltfiles`, `xp_loginconfig` und den msdb-Proxy-Objekten abgewiesen; SCOM braucht zusaetzlich Rechte in master und msdb sowie einen Benutzer in jeder Datenbank. `Install-sqmDiscoveryRole` kennt deshalb jetzt drei Produkte (`-Product ServiceNow|Qualys|SCOM`), jedes mit festem Rollennamen: `SnowDisco`, `Qualis_Scan`, `SCOM_Scan`. `-RoleName` bietet diese Namen per Tab-Vervollstaendigung an und akzeptiert jeden anderen Namen; ein angebotener Name ohne `-Product` waehlt das Produkt, ein freier Name ohne `-Product` bedeutet ServiceNow.

Qualys (nach "MS SQL Server 2005-2019", Restricted, Schritt 3b mit den optionalen Rechten): Serverrolle mit ALTER TRACE, VIEW SERVER STATE, VIEW ANY DEFINITION; in master eine Datenbankrolle mit SELECT auf neun Katalogsichten (auch `sys.trace_events` und `sys.traces`) und EXECUTE auf `xp_loginconfig`; in msdb EXECUTE auf `sp_enum_login_for_proxy` und `sp_enum_proxy_for_subsystem`, SELECT auf `sysproxies` und `sysproxylogin`. SCOM (nach dem Low-Privilege-Skript des SQL-Server-Management-Packs, Agent-Variante): VIEW ANY DATABASE, VIEW ANY DEFINITION, VIEW SERVER STATE; in master `xp_readerrorlog`, `xp_instance_regread` und drei Katalogsichten; in msdb die Job-, Zeitplan- und Log-Shipping-Tabellen, drei Prozeduren und die Mitgliedschaft in SQLAgentReaderRole; Benutzer und Datenbankrolle in jeder online befindlichen, beschreibbaren Datenbank (bei einer AG nur auf dem Primary). Der Rollenname gilt fuer Server- und Datenbankrolle. Ein GRANT auf ein fehlendes Objekt (aeltere Version) stoppt die uebrigen nicht, er erscheint in `Warnings` und der Status ist `Warnung`.

Die Standardrolle heisst jetzt `SnowDisco` (vorher `SQL_ServiceNow_Discovery`); eine bereits angelegte alte Rolle bleibt bestehen und muss bei Bedarf von Hand entfernt werden. `Test-sqmDiscoveryAccess` vergleicht jede der drei Standardrollen gegen die Definition ihres Produkts.

Policy-Based Management: Eine aktive Policy mit "On change: prevent" laesst den Server-Trigger `syspolicy_server_trigger` CREATE LOGIN, ALTER SERVER ROLE und GRANT zurueckrollen. `Install-sqmDiscoveryRole` prueft das vorab (rein T-SQL), meldet die Policy-Namen in `BlockingPolicies` und deaktiviert, nur wenn Policy und Trigger aktiv sind, ausschliesslich diesen Trigger fuer die Dauer der Einrichtung; ein finally-Block schaltet ihn auch nach einem Fehler wieder ein. Die Policies selbst werden nicht veraendert. `-SkipPolicyHandling` laesst PBM unberuehrt.

Geprueft: 15 neue Unit-Tests, Quality Gate OK; live auf SQL Server 2025: alle drei Produkte und ein freier Rollenname angelegt, zweiter Lauf ohne Aenderung, danach die sieben Qualys-Pruefabfragen und die optionalen Kontrollen als Login der jeweiligen Rolle (Qualys-Rolle: alle 15 bestanden), die SCOM-Abfragen (xp_readerrorlog, sp_help_job, sysjobs_view, index_physical_stats und weitere) bestanden. Nicht live geprueft: der Trigger-Pfad von PBM (die Linux-Instanz legt eine "On change: prevent"-Policy an, erzeugt aber den Trigger nicht; nur gemockt getestet), das Anlegen von Domaenenkonten und echte Availability Groups. Die Pruefung der Datenbankebene fehlt noch in `Test-sqmDiscoveryAccess` (es vergleicht die Serverrechte der Rolle).

## [1.9.232.0] - 2026-11-19

### Behoben: Install-sqmDiscoveryRole - "Login existiert nicht und ist kein Windows-Konto" bei Konten ohne Domaene

`Install-sqmDiscoveryRole -LoginName 'svc_servicenow'` brach ab, wenn das Login auf dem Server noch fehlte: Ein Name ohne Backslash wurde pauschal als SQL-Login behandelt, das die Funktion nie anlegt. Legte man das Windows-Login vorher von Hand an, lief alles durch. Jetzt wird ein Name ohne Domaene (`svc_x` oder `svc_x@corp.local`) auf dem ausfuehrenden Rechner als Windows-Konto aufgeloest (SID, danach zurueck in `DOMAIN\Name`), das Login mit dem aufgeloesten Namen angelegt und das Ergebnis in `LoginName` gemeldet. Existiert der aufgeloeste Name schon als Login, wird er nur aufgenommen. Laesst sich der Name nicht als Windows-Konto aufloesen, bleibt es beim Abbruch, jetzt mit einer Meldung, die `DOMAIN\Name` empfiehlt; ein SQL-Login wird weiterhin nie angelegt. Ausserdem werden Leerzeichen am Anfang und Ende von `-LoginName` und `-RoleName` abgeschnitten (kopierte Namen mit Leerzeichen am Ende galten als anderer Kontoname).

Geprueft: 2 neue Unit-Tests (Aufloesung, Leerzeichen) und der geaenderte Test fuer das nicht aufloesbare Konto, Quality Gate OK, die Aufloesung unter Windows PowerShell 5.1 mit einem lokalen Konto und einem nicht vorhandenen Namen. Nicht geprueft: das Anlegen eines Domaenenkontos gegen einen echten Server (das Labor hat keine Domaene); die Aufloesung nutzt die Domaene des ausfuehrenden Rechners, nicht die des Zielservers.

## [1.9.231.0] - 2026-11-18

### Neu: Install-sqmDiscoveryRole und Set-sqmDiscoveryWmiAccess - Rolle und WMI-Rechte fuer das ServiceNow-Dienstkonto

Der ServiceNow-Scan fuer SQL Server scheiterte teilweise still: Auf der SQL-Seite fehlten Rechte, auf der Windows-Seite reichte WMI nicht aus. Beide Seiten lassen sich jetzt aus dem Modul einrichten und mit `Test-sqmDiscoveryAccess` pruefen.

`Install-sqmDiscoveryRole` legt die Serverrolle `SQL_ServiceNow_Discovery` an (Name per `-RoleName` aenderbar) und vergibt genau das, was die Abfragen des Patterns "MSSql DB On Windows" brauchen: `VIEW ANY DEFINITION` (Katalogsichten wie `sys.master_files` und die AG-Sichten; ohne das Recht kommen null Zeilen statt eines Fehlers zurueck), `VIEW ANY DATABASE` (explizit, damit eine Haertung von `public` den Scan nicht trifft) und `VIEW SERVER STATE` fuer die DMVs (ab SQL Server 2022 das feinere `VIEW SERVER PERFORMANCE STATE`). Kein sysadmin, kein db_owner, kein Zugriff auf Nutzdaten. Mit `-LoginName` wird das Konto aufgenommen; ein fehlendes Windows-Login wird angelegt, ein fehlendes SQL-Login nicht. Wiederholbar (die GRANTs stellen auch ein spaeter entzogenes Recht wieder her), `-WhatIf` und Serverliste per Pipeline.

`Set-sqmDiscoveryWmiAccess` setzt die Windows-Seite: auf `Root\CIMv2` und allen `Root\Microsoft\SqlServer\ComputerManagement*`-Namespaces die Rechte "Enable Account" und "Remote Enable" (nur fuer den Namespace und seine Unter-Namespaces, Eintraege anderer Konten bleiben unveraendert; "Execute Methods" nur mit `-AllowExecuteMethods`) und die Mitgliedschaft in der lokalen Gruppe "Distributed COM Users". Remote Registry wird nur gemeldet (Zustand, Starttyp), nie geaendert. Modi `Check` (Standard, aendert nichts), `Apply` und `Remove` (Rueckweg), `-WhatIf`, mehrere Rechner, `-Credential` fuer Remote. Nutzt CIM statt WMI-Cmdlets, laeuft also unter Windows PowerShell 5.1 und PowerShell 7. Braucht lokale Administratorrechte auf dem Zielrechner.

### Erweitert: Test-sqmDiscoveryAccess - Abgleich mit dem Einrichten

Die Definition, was ein Discovery-Konto braucht, steht jetzt an einer einzigen Stelle (privat: `Get-sqmDiscoveryDefinition`) und wird von allen drei Funktionen benutzt, Einrichten und Pruefen koennen also nicht auseinanderlaufen. Neu in `Test-sqmDiscoveryAccess`: Ist `-ServerRole` die Standardrolle `SQL_ServiceNow_Discovery`, wird auch die Rolle selbst gegen die Definition verglichen (`RoleMissingPermissions`, Befund mit Hinweis auf `Install-sqmDiscoveryRole`); eine andere Rolle wie `SQL_Inventory_RO_Basic` hat bewusst andere Rechte und wird nicht verglichen. Mit `-CheckWmi` (und `-WmiCredential`) wird zusaetzlich die WMI/DCOM-Seite auf dem Host der Instanz geprueft; fehlende WMI-Rechte zaehlen als Fehler, weil die Serverdaten sonst leer bleiben, eine nicht erreichbare WMI-Seite wird als Befund gemeldet statt abzubrechen. Der Bericht hat dafuer eine eigene Spalte.

Geprueft: 29 neue Unit-Tests (Definition, Rollenanlage idempotent und mit -WhatIf, Drift der Rolle, WMI gemockt) und live gegen SQL Server 2022 unter Windows PowerShell 5.1: Rolle anlegen, zweiter Lauf ohne Aenderung, Abfragen der Pattern-Tabellen als Rollenmitglied, Drift nach `REVOKE VIEW ANY DEFINITION` erkannt und per Install repariert. Nicht live geprueft: das Schreiben der WMI-Namespace-Rechte (braucht lokale Administratorrechte, hier nur gemockt getestet) und echte Availability Groups (HADR war im Labor aus; es gab keinen Berechtigungsfehler, aber auch keine AG-Zeilen).

## [1.9.230.0] - 2026-11-16

### Behoben: Export-sqmDatabaseLogins - "Ein HASHED-Kennwort kann nicht fuer einen Anmeldenamen festgelegt werden, fuer den CHECK_POLICY aktiviert ist"

Das erzeugte Skript setzte den Passwort-Hash und CHECK_POLICY = ON in einem einzigen ALTER LOGIN. SQL Server lehnt das ab, sobald das Login auf dem Ziel schon existiert und dort CHECK_POLICY aktiv ist; beim Import brach der Block mit dem Fehler 15128 ab. Jetzt schaltet der Block fuer die Aenderung zuerst CHECK_EXPIRATION und CHECK_POLICY aus, setzt den Hash und stellt danach die Flags der Quelle wieder her (derselbe Ablauf wie im Login-Sync fuer AlwaysOn). CREATE LOGIN legt das Login mit OFF/OFF an und setzt die Flags anschliessend per ALTER LOGIN. Gegen SQL Server 2022 geprueft: der alte ALTER scheitert mit genau dieser Meldung, der neue Ablauf behaelt Hash, SID und Flags bei.

## [1.9.229.0] - 2026-11-14

### Erweitert: Distributed-AG-Vorabpruefung fuer Autoseed und der Assistent fuer laengere Pausen

Test-sqmDistributedAgMigrationPrerequisite prueft jetzt zusaetzlich, was ein Seeding erst nach dem Start scheitern laesst: TDE-Zertifikate auf dem Ziel (gleicher Thumbprint, sonst Blocker), den Seeding-Modus aller Ziel-Replikate (muss AUTOMATIC sein, sonst Blocker), fruehere fehlgeschlagene Seeding-Laeufe auf dem Ziel, den freien Platz der Log-Volumes auf der Quelle (das Log kann waehrend des Seedings nicht abgeschnitten werden), FILESTREAM- und In-Memory-Dateien sowie bei mehreren Ziel-Replikaten den Hinweis, CREATE ANY DATABASE dort von Hand zu vergeben (das Recht ist nicht abfragbar). Fehlende Dateipfade auf dem Ziel sind unter SQL Server 2016 ein Blocker (Pfade muessen identisch sein), sonst eine Warnung. Bei manuellem Seeding entfallen die Autoseed-Pruefungen. Pruefungsnamen und Gruppen gibt es jetzt auch auf Englisch (NameEn, CategoryEn). Die neuen Abfragen wurden gegen SQL Server 2025 auf Syntax und Objektnamen geprueft; gegen eine echte AG liefen sie im Labor nicht.

Show-sqmDistributedAgGui: Eine Woche zwischen dem ersten Seeding und dem Cutover ist abgedeckt. Die Startseite zeigt den Zustandsordner (fuer ein Fortsetzen auf einem anderen Rechner `-StatePath` auf eine Freigabe setzen), die Meldung bei einer Sperre nennt den Pfad der Sperrdatei, die Datenbankliste wird bei jeder Aktualisierung der Synchronisationsseite neu gelesen (neue Datenbanken erscheinen im Protokoll), der Startzeitpunkt der Listener-Wartezeit wird im Zustand gespeichert und das Failover verlangt eine dritte Bestaetigung, dass Logins, Agent-Jobs und Linked Server uebertragen sind. 8 neue Tests.

## [1.9.228.0] - 2026-11-14

### Neu: Show-sqmDistributedAgGui - Assistent fuer die Migration auf einen neuen AlwaysOn-Cluster

Eine GUI im Stil eines Windows-Assistenten fuehrt durch die Migration per Distributed AG: Verbinden (Quelle und Ziel, Windows- oder SQL-Anmeldung, AG-Auswahl aus der Live-Abfrage), Konfiguration mit Live-Pruefung jedes Feldes, Vorabpruefung, Zusammenfassung mit T-SQL-Vorschau und Trockenlauf, Ausfuehrung, Synchronisation, Failover mit Rollback, danach Listener-Umzug und Abschluss (gleiche Reihenfolge wie im Cut-Over-Ablaufplan: erst Failover, dann Listener). Modi: Neue Migration, Fortsetzen einer unterbrochenen Migration und Betrieb (Health, Failover, Rollback einer bestehenden Distributed AG). Deutsch und Englisch, umschaltbar.

Alle Aktionen laufen in einem Hintergrund-Runspace, das Fenster bleibt bedienbar. Fehler werden mit Ursache, Loesungsvorschlag und technischer Meldung angezeigt; je Schritt gibt es Wiederholen, Ueberspringen (nur bei "existiert bereits") und Abbrechen. Der Stand wird ohne Kennwoerter als JSON gespeichert, eine Sperrdatei verhindert zwei Assistenten auf derselben Migration (verwaiste Sperren werden uebernommen). Das Failover ist gesperrt, bis alle Datenbanken bereit sind, und verlangt die Eingabe des DAG-Namens. Der Listener-Umzug erzwingt Reihenfolge und Wartezeit und erzeugt die Anweisung fuer das Cluster-/AD-Team zum Kopieren. Das Entfernen der Distributed AG nach der Migration wird nur als T-SQL zum Kopieren angeboten, nicht automatisch ausgefuehrt.

### Neu: Test-sqmDistributedAgMigrationPrerequisite - rein lesende Vorabpruefung

Prueft je Seite Erreichbarkeit, sysadmin, SQL-Version und Edition, Always On, AG vorhanden und PRIMARY, AG gesund, Konflikte mit anderen Distributed AGs, Endpoint (Status, Port, Rolle), CONNECT-Recht des Dienstkontos der Gegenseite, Datenbankzustand, Namenskollisionen, Dateipfade und freien Platz auf dem Ziel, DNS und Port der FQDNs sowie den Backup-Pfad bei manuellem Seeding. Jede Pruefung liefert Schweregrad (Blocker oder Warnung), Meldung und Loesung in Deutsch und Englisch.

### Fix: Invoke-sqmDistributedFailover fuehrt das Failover einer Distributed AG nach dem dokumentierten Ablauf aus

Bisher lief `ALTER AVAILABILITY GROUP [DAG] FAILOVER`; fuer eine Distributed AG ist das nicht der vorgesehene Weg, und weil `Invoke-DbaQuery -ErrorAction Stop` bei Fehlern nicht wirft, meldete die Funktion trotzdem SUCCESS. Jetzt: beide Seiten auf SYNCHRONOUS_COMMIT, warten bis SYNCHRONIZED, alten Primary auf SECONDARY, auf dem Ziel `FORCE_FAILOVER_ALLOW_DATA_LOSS` (sicher, weil synchron). Kommt die Synchronisation nicht zustande, wird auf ASYNCHRONOUS_COMMIT zurueckgesetzt und nichts umgeschaltet; scheitert der Schritt nach dem Umschalten des alten Primary, nennt die Fehlermeldung den Rettungsbefehl. Neuer Parameter `-TargetInstance` (Instanz des Forwarders, Pflicht) und `-SyncTimeoutSeconds`. Rollback: gleiche Funktion mit vertauschten Instanzen. Die Bereitschaftspruefung stuetzt sich nicht mehr auf Test-sqmDistributedAgReadiness (dessen Check 3 liest eine nicht vorhandene DMV), sondern auf den Datenbank-Replikationszustand mit Queue-Grenzen.

### Fix: Distributed-AG-Funktionen melden Fehler jetzt wirklich

In New-sqmDistributedAvailabilityGroup, Add-sqmDatabaseToDistributedAg, Complete-sqmListenerMigration, Move-sqmAlwaysOnListener, Invoke-sqmListenerMigrationPrep und Invoke-sqmDistributedFailover fehlte an jedem `Invoke-DbaQuery` das `-EnableException`; Fehler wurden verschluckt und die Funktion meldete Erfolg. New-sqmDistributedAvailabilityGroup und Add-sqmDatabaseToDistributedAg riefen ausserdem `ShouldProcess` nie auf, ein `-WhatIf` hat also real ausgefuehrt. Beides ist behoben.

### Erweitert: New-sqmDistributedAvailabilityGroup, Add-sqmDatabaseToDistributedAg, Complete-sqmListenerMigration

- New-sqmDistributedAvailabilityGroup: `-DistributedAgName` (bisher fest `<Quelle>_<Ziel>`) und `-EndpointPort` (bisher fest 5022 in der LISTENER_URL). Wiederaufnahme: bestehende Distributed AG und bereits erfolgter Join werden uebersprungen.
- Add-sqmDatabaseToDistributedAg: mit `-SourceAvailabilityGroupName` und `-TargetAvailabilityGroupName` der richtige Ablauf (Datenbank in die Quell-AG, bei Manual Backup/Restore NORECOVERY und Join an die Ziel-AG statt an den Namen der Distributed AG, bei Automatic Seeding nur Quell-AG). Ohne die neuen Parameter bleibt das bisherige Verhalten.
- Complete-sqmListenerMigration: `-ListenerPort` (bisher fest 1433).

Die Schrittmeldungen der Funktionen kommen ueber den Information-Stream (Tag `sqmStep`) und werden von der GUI angezeigt. Das Failover mit der neuen Reihenfolge und der Listener-Umzug wurden im Labor nicht gegen zwei echte Cluster getestet (keine zwei WSFC-Cluster vorhanden); gegen SQL Server 2022 verifiziert sind die T-SQL-Abfragen (Syntax und Objektnamen), die Vorabpruefung und die GUI-Kette bis zur Fehleranzeige. 62 neue Tests.

## [1.9.227.0] - 2026-11-13

### Neu: Get-sqmUnencryptedConnection - unverschluesselte Verbindungen und die Instanzen, die sie annehmen

Liest je Instanz ForceEncryption (und ab SQL Server 2022 ForceStrictEncryption) aus `sys.dm_server_registry` und die aktuell offenen Verbindungen mit `encrypt_option = 'FALSE'` aus `sys.dm_exec_connections`. Gleiche Verbindungen (Login, Host, Programm, Client-Adresse, Transport, Authentifizierung) werden mit Anzahl, Session-IDs und aeltester Anmeldung zusammengefasst; Remote-Verbindungen sind Warning, lokale nur mit `-IncludeLocal` (Info), Shared Memory nie. `-InstanceSummary` liefert je Instanz, ob sie unverschluesselt annimmt. Unter Linux ist ForceEncryption nicht lesbar; eine beobachtete unverschluesselte Remote-Verbindung gilt dann als Beweis, dass die Instanz annimmt. Fehlt VIEW SERVER STATE, wird das Ergebnis als nicht belastbar gekennzeichnet (sonst waere nur die eigene Verbindung sichtbar und "nichts gefunden" falsch). Bericht als HTML/TXT/CSV. Der Bericht ist eine Momentaufnahme; vor dem Einschalten von ForceEncryption zu verschiedenen Zeiten wiederholen. 8 neue Tests.

### Install.ps1: dbatools-Pruefung kann uebersprungen werden und laeuft hoechstens einmal pro Tag

Die Wartezeit kommt von der Abfrage nach einer neueren dbatools-Version (`Find-Module` gegen PSGallery), nicht von der lokalen Pruefung: gemessen 17 bis 23 s je Aufruf, die lokale Versionspruefung dauerte 19 ms. Neu: `-SkipDbatoolsUpdateCheck` ueberspringt die Abfrage; ohne den Schalter wird sie nur einmal in 24 Stunden gestellt (Merker in `%ProgramData%\MSSQLTools\dbatools-update-check.json`) und zeigt ihre Dauer an. Fehlendes dbatools wird weiter installiert, am Standort mit Freigabelaufwerk wird weiter von dort synchronisiert.

## [1.9.226.0] - 2026-11-13

### Neu: Get-sqmProviderInventory - Server-Inventar als eine HTML-Datei mit eingebautem Viewer

Fuer Auslagerungen und Provider-Anfragen: Die Funktion laeuft lokal auf dem Server und schreibt EINE selbsttragende HTML-Datei je Server (OS, CPU/RAM, Platten, SQL-Version/Edition/Ausbau, Datenbanken mit Groesse, Compat, Recovery und Backupdauer, Lastwerte, HA/DR, Abhaengigkeiten, Komponenten, optional Agent-Jobs, dazu Logins, DB-User, Rollen und Rechte). Die Datei braucht weder PowerShell noch Excel noch Internet, nur einen Browser. Im Viewer werden die HTML-Dateien weiterer Server per Drag and Drop zusammengefuehrt, Anwendung und Obergruppe je Server gepflegt (einzeln oder fuer markierte Server), die Security-Daten ein- und ausgeblendet (System-Logins und sysadmin-Mitglieder standardmaessig ausgefiltert), Servernamen anonymisiert und das Ergebnis als CSV, Excel (.xlsx) oder als reduzierte **Provider-HTML ohne Security-Daten** exportiert. Ein Pruefbericht meldet fehlende Zuordnungen, nicht erreichbare Instanzen, Lesefehler, alte Scans und ungescannte AlwaysOn-Partnerknoten. Ein zweiter Scan fuer den Security-Teil ist nie noetig.

Der Scan ist rein lesend, speichert keine Job-Step-Befehle (nur externe Referenzen) und kommt ohne dbatools aus. Die HTML-Datei des Scans enthaelt die Security-Daten und ist nur fuer den internen Gebrauch; weitergegeben wird die Provider-HTML oder der Excel-Export. Ersetzt das eigenstaendige Skriptpaar sqmProviderInventory (Scan plus Merge nach Excel). 6 neue Tests.

## [1.9.225.0] - 2026-11-12

### Fix: Invoke-sqmRestoreDatabase setzt die Datenbank vor dem Restore OFFLINE statt SINGLE_USER

SINGLE_USER hat eine prinzipbedingte Luecke: Sobald die eigene Verbindung geschlossen ist, ist der einzige Verbindungs-Slot frei, und jede Fremdsession (Monitoring, Connection-Pool, Agent) kann ihn vor `Restore-DbaDatabase` belegen ("Exclusive access could not be obtained"). Der Retry mit `Stop-DbaProcess` konnte gegen schnell reconnectende Sessions verlieren. Jetzt wird die Datenbank per `SET OFFLINE WITH ROLLBACK IMMEDIATE` gesperrt: eine OFFLINE-Datenbank nimmt keine Verbindungen an, es gibt keinen Slot zu stehlen. Nach dem Restore ist sie ONLINE/MULTI_USER. Schlaegt OFFLINE fehl, bleibt SINGLE_USER als Rueckfall. Scheitert der Restore, wird die Datenbank wieder ONLINE gesetzt. Gegen SQL Server 2025 mit vier dauerhaft reconnectenden Fremdsessions verifiziert.

## [1.9.224.0] - 2026-11-10

### Neu: Export-sqmDatabaseLogins -LatestCopy schreibt zusaetzlich eine Datei mit festem Namen

Mit einem Verzeichnis als `-OutputPath` entsteht weiterhin je Lauf eine Datei mit Zeitstempel (Historie, `-KeepLatest`). Neu: `-LatestCopy` schreibt zusaetzlich `DatabaseLogins_<Datenbank>_<Instanz>_latest.sql` mit demselben Inhalt unter konstantem Namen, atomar ueber `.tmp`. Gedacht fuer Kopierjobs und Fremdtools sowie `Import-sqmDatabaseLogins -InputPath <Pfad der _latest-Datei>`. `-KeepLatest` zaehlt und loescht die _latest-Datei nie, der Verzeichnismodus des Imports ignoriert sie (nur Dateien mit Zeitstempel). Mit einem vollen Dateipfad als `-OutputPath` wirkt der Schalter nicht (Warnung). Ergebnis hat neu `LatestFile`. 2 neue Tests.

## [1.9.223.0] - 2026-11-10

### Neu: New-sqmAgentCommandJob legt den Job auf allen AlwaysOn-Replicas an

Ist die Instanz Mitglied einer Availability Group, wird der Job (Steps, Zeitplan, `-StartJob`) jetzt automatisch auch auf allen anderen Replicas angelegt, damit er auf jedem Knoten erscheint und einem Failover folgt. `-SkipAlwaysOnPropagation` beschraenkt auf die angegebene Instanz. Auf den Replicas wird ein vorhandener gleichnamiger Job ersetzt; mit `-AppendStep` werden die Steps dort angehaengt (fehlt der Job dort, wird er nur mit den neuen Steps angelegt, mit Warnung). `Parameters.SqlInstance`-Werte, die der angegebenen Instanz entsprechen, werden pro Knoten auf dessen Namen umgesetzt. Fuer Steps, die nur auf dem Primary arbeiten sollen, `PrimaryOnly = $true` setzen. Ergebnis hat neu `Replicas`; scheitert ein Replica, ist `Status` = `PartialSuccess`. 2 neue Tests.

## [1.9.222.0] - 2026-11-10

### Behoben: New-sqmAgentCommandJob -AppendStep scheitert nicht mehr an doppelten Stepnamen

Beim Anhaengen desselben Befehls an einen vorhandenen Job brach die Funktion mit "StepName existiert bereits" ab, weil der abgeleitete Stepname (= Funktionsname) nur innerhalb von `-Command` auf Eindeutigkeit geprueft wurde. Bei `-AppendStep` werden jetzt die vorhandenen Steps des Jobs mit einbezogen: abgeleitete Namen bekommen einen Zaehler (`Name_2`, `Name_3`, ...), ein ausdruecklich per `StepName` vergebener Name, der schon existiert, ergibt eine klare Fehlermeldung. Da die Parameterdatei (.clixml) den Stepnamen enthaelt, ueberschreiben sich gleiche Befehle dadurch auch nicht mehr gegenseitig.

## [1.9.221.0] - 2026-11-09

### Behoben: Invoke-sqmLogShrink bricht bei READ_ONLY-Datenbanken nicht mehr mit Fehler ab

Bei einer schreibgeschuetzten Datenbank schlug DBCC SHRINKFILE auf dem Log fehl, was korrekt, aber unerwuenscht als Fehler gemeldet wurde. Solche Datenbanken werden jetzt erkannt und mit Status `Skipped` uebersprungen.

## [1.9.220.0] - 2026-11-09

### Behoben: GUI uebergab Hashtable-Parameter als Text

Parameter vom Typ `[hashtable]` oder `[hashtable[]]` (z. B. `-Command` bei `New-sqmAgentCommandJob`) wurden im GUI als reiner Text gebunden und scheiterten mit "cannot convert ... to hashtable[]". Das Feld nimmt jetzt eine Befehlszeile (`Funktion -Parameter Wert -Switch`, mehrere Schritte mit `;` getrennt) oder ein Hashtable-Literal entgegen und baut daraus `@{ FunctionName; Parameters }`. Es werden nur feste Werte gelesen (Variablen ausser `$true`, `$false`, `$null` werden abgelehnt), nichts wird ausgefuehrt. Die Vorschau zeigt den fertigen Aufruf, bei ungueltiger Eingabe erscheint eine Meldung.

## [1.9.219.0] - 2026-11-04

### Neu: Test-sqmTdpBackup faellt ohne SQL-Zugriff auf die Dateipruefung zurueck

Ist die Instanz per SQL nicht erreichbar (Login, Port, Dienst gestoppt), bricht `Test-sqmTdpBackup` nicht mehr ab, sondern prueft ueber `Test-sqmTdpConfiguration` Konfiguration und Logs auf dem Host der Instanz. Der SQL-Fehler erscheint als eigener kritischer Befund (Kategorie SQL) mit dem Hinweis, dass Agent-Job, Tracking-Tabellen und Backup-Alter in diesem Lauf nicht geprueft wurden; das Ergebnisobjekt hat `SqlReachable = $false`, der Gesamtstatus ist dadurch immer Critical, `DatabaseRows` ist leer. Der Host stammt aus dem Instanznamen; bei einem Listener-Namen kann das ein anderer Rechner sein als der, auf dem TDP laeuft (dann `Test-sqmTdpConfiguration -ComputerName` direkt aufrufen). `-NoFileFallback` stellt das alte Verhalten her (Verbindungsfehler wird geworfen). `Test-sqmTdpConfiguration` bekommt dafuer `-AdditionalFinding`, damit der SQL-Befund im Bericht steht. Ergebnisobjekt von `Test-sqmTdpBackup` hat neu `SqlReachable`. 4 neue Tests.

## [1.9.218.0] - 2026-11-04

### Neu: Test-sqmTdpConfiguration

Variante von `Test-sqmTdpBackup` ganz ohne SQL-Server-Zugriff: prueft nur die TDP-Konfiguration und die TDP-Logs, lokal oder ueber die Admin-Freigabe eines anderen Computers (`-ComputerName`), und nennt zu jedem Befund einen Loesungshinweis. Konfiguration: `BackupPlan.json` (vorhanden, gueltiges JSON, keine Platzhalter, gueltige Wochentage, ein FULL-Tag, Datenbanken gewaehlt, keine Duplikate), `tdpsqlc.exe`, `dsm.opt` (TCPServeraddress), `tdpsql.cfg`, `TdpBackup.config`, CMD-Wrapper (gibt den Exit-Code weiter, findet `Backup-TdpFull.ps1`), Log-Verzeichnis. Logs: neueste Wrapper-Logs (FAILED oder unvollstaendig), Datenbank-Logs und `tdpsql.log` mit ANS/ACN/ACO-Meldungen der letzten `-LogDays` Tage (E = Warning, S = Critical). `-TestTsmServer` testet TCP zum TSM-Server (nur lokal). Nicht abgedeckt, weil es SQL braucht: Agent-Job, Tracking-Tabellen, Backup-Alter in msdb; dafuer bleibt `Test-sqmTdpBackup`. 11 Unit-Tests, die SQL-Zugriff ausdruecklich verbieten.

### Geaendert: Test-sqmTdpBackup

Die Datei- und Log-Pruefung liegt jetzt im privaten Baustein `Invoke-sqmTdpFileCheck`, den beide Funktionen nutzen. Verhalten von `Test-sqmTdpBackup` unveraendert (24 Tests gruen).

## [1.9.217.0] - 2026-11-04

### Neu: Test-sqmTdpBackup

Prueft die TDP-Backup-Loesung (Agent-Job `TDP_Backup_Daily`, CMD-Wrapper, `Backup-TdpFull.ps1`, `BackupPlan.json`, Tracking-Tabellen in master, TDP/TSM-Clientdateien) von Ende zu Ende und nennt zu jedem Befund einen Loesungshinweis (Schwere Critical, Warning, Info; Info aendert den Gesamtstatus nicht). Die Funktion vertraut keiner einzelnen Quelle, weil manche Fehler in den ueblichen Stellen keine Spur hinterlassen (der Job meldet Erfolg, gesichert wurde nichts).
Bereiche: **Agent** (Dienst laeuft, Job vorhanden und aktiv, aktiver Zeitplan, CmdExec-Step, Proxy aktiv, letzter Lauf ok und nicht ueberfaellig, haengender Lauf, fehlgeschlagene Laeufe der letzten Tage), **Tracking** (Tabellen und Prozeduren in master; BackupLog wird bei jedem Job-Lauf beschrieben, sonst "Job erfolgreich, Skript hat nichts getan"), **Plan** (TDP_BackupPlan gefuellt; Plan-Datenbank ohne BackupStatus-Zeile wird wegen des INNER JOIN nie gesichert; verschwundene Datenbanken; Benutzerdatenbanken ausserhalb des Plans; JSON gegen Tabelle), **Backups** (Alter des neuesten TDP-Backups je Datenbank aus msdb ueber `device_type = 7`, unabhaengig von den Tracking-Tabellen; Grenzen aus dem Zeitplan der `BackupPlan.json` abgeleitet; Folgefehler laut BackupStatus mit Fehlermeldung; SUCCESS im BackupLog ohne passendes Backup in msdb; Nicht-TDP-Full neuer als das TDP-Full, weil die Differentials dann am fremden Full haengen und die Wiederherstellung aus TSM scheitert; Differential ohne Full; FULL-Recovery ohne Log-Backup, da das TDP-Skript nur Full/Diff sichert), **Dateien** (tdpsqlc.exe, dsm.opt, tdpsql.cfg, TdpBackup.config; BackupPlan.json gueltig, ohne Platzhalter, gueltige Wochentage, keine Duplikate; Wrapper gibt den Exit-Code weiter und findet `Backup-TdpFull.ps1`), **Logs** (Wrapper-Logs mit FAILED oder unvollstaendig, ANS/ACN/ACO-Meldungen mit Endbuchstabe E oder S in den TDP-Logs und `tdpsql.log` der letzten 7 Tage; Hinweise fuer ANS1017E, ANS1025E, ANS1035S), **TSM-Server** (`-TestTsmServer`: TCP-Test gegen TCPServeraddress/TCPPort aus dsm.opt, nur lokal).
Dateien einer Remote-Instanz werden ueber die Admin-Freigabe des Hosts gelesen (Host aus `ComputerNamePhysicalNetBIOS`, auch bei Listener-Verbindung). Bericht als TXT, CSV und HTML, `-NoReport` liefert nur das Objekt (`Findings`, `DatabaseRows`). 24 Unit-Tests.

## [1.9.216.0] - 2026-11-04

### Neu: Copy-sqmBackupFile

Kopiert die neueste Backup-Datei eines Ola-Backup-Verzeichnisses von einem der beiden AG-Knoten nach Ziel, optional unter anderem Namen. Wann das passiert,
steuert der Agent-Job (Zeitplan, Wochentag); die Funktion kennt kein Datum. Quelle ist das Ola-Stammverzeichnis (`F:\...\Usr-DB\SERVER$AG`) plus `-Database`; darunter wird
`<Datenbank>\FULL`, `\DIFF` oder `\LOG` per Platzhalter durchsucht (Ola haengt Datum und Uhrzeit an den Namen). Standardmuster: Full und Diff `*.bak`, Log `*.trn`, mit `-SourceFile`
ueberschreibbar. Der Quellpfad ist auf beiden Knoten gleich: lokal wird direkt gesucht, auf den anderen Replikaten (aus `sys.availability_replicas`) ueber die Admin-Freigabe; gewaehlt wird die
Datei mit dem neuesten Aenderungszeitpunkt, bei Gleichstand die lokale. Bei gestripten Backups ist das die neueste einzelne Datei. `-BackupType Full,Diff,Log` waehlt, ob nur Full oder auch Log
mitgenommen wird (je Typ eine Datei). Ziel: `-TargetPath` und optional `-TargetFile`, ohne Dateiname bleibt der Quellname; beide kennen `{Database}` und `{Type}`. Kopiert wird ueber eine
temporaere Datei und Umbenennen, damit nie eine halbe Datei unter dem Endnamen liegt. Existiert das Ziel: identisch (Groesse und Zeitpunkt) = `UpToDate`, abweichend = `Exists`, ausser mit
`-Overwrite`. Ein nicht erreichbarer anderer Knoten bricht ab, weil dort die neuere Datei liegen koennte. 18 Unit-Tests. Live unter Windows PowerShell 5.1 mit Ola-Namen (`$` im Pfad),
Platzhalter-Zielname, zweitem Lauf, Overwrite und Log geprueft. Noch nicht gegen ein echtes AG-Paar gelaufen.

### Neu: Copy-sqmBackupToAgPeer -Recurse

Ola legt die Backups in Unterordnern ab (`<Verzeichnis>\<Server$AG>\<Datenbank>\FULL`). Ohne `-Recurse` kopierte die Funktion nur die Dateien direkt im angegebenen Verzeichnis und
haette diese Struktur nicht erfasst. Mit `-Recurse` (robocopy `/E`) werden Unterordner samt Struktur auf die Partner kopiert; geloescht wird weiterhin nichts.

## [1.9.215.0] - 2026-11-03

### Neu: Set-sqmTempDbFileCount

Gegenstueck zu `Test-sqmTempDbFileCount`: legt fehlende TempDB-Datendateien online an (`ALTER DATABASE tempdb ADD FILE`, kein Neustart). Ohne `-FileCount` gilt die Empfehlung des Tests:
min(logische Kerne der Zielinstanz, MaxFiles). Neue Dateien bekommen die Groesse der groessten vorhandenen Datei, dieselbe feste Autogrowth-Schrittweite wie die erste Datei (bei Prozentwachstum
64 MB, oder `-FileGrowthMB`), liegen im Ordner der ersten Datei (oder `-Path`) und heissen wie bei der Installation (`temp9`, `tempdb_mssql_9.ndf`); belegte Namen und Pfade werden uebersprungen.
`-EqualizeSize` ruft danach `Set-sqmTempDbFileSize` auf und bringt auch die kleineren vorhandenen Dateien auf dieselbe Groesse. Vorabpruefung: freier Platz auf dem Ziellaufwerk, sonst Abbruch ohne
Aenderung. `-WhatIf` wird beachtet. Entfernen von Dateien ist bewusst nicht enthalten (eine benutzte Datei laesst sich online nicht leeren, live auf DEV01 bestaetigt: EMPTYFILE scheitert);
ist die Anzahl schon hoeher als gewuenscht, kommt `Skipped`. 11 Unit-Tests, live gegen SQL Server 2022 (DEV01, Windows PowerShell 5.1): WhatIf, Anlegen, zweiter Lauf = Skipped.
Die Warnung von `Test-sqmTempDbFileCount` nennt die neue Funktion.

## [1.9.214.0] - 2026-11-03

### Behoben: Set-sqmMaxDop meldete Error, obwohl MAXDOP gesetzt war

`Set-DbaSpConfigure -EnableException` wirft "Value to set is the same as the existing value. No work being performed.", sobald ein Wert schon dem Ziel entspricht. Aenderte sich nur MAXDOP
und stand der Cost Threshold schon auf 50 (oder umgekehrt, oder lief die Funktion ein zweites Mal), brach die Funktion ab und meldete `Status = Error`, obwohl der erste Wert bereits gesetzt war.
Jetzt wird nur gesetzt, was sich aendert; ist alles schon richtig, kommt `Success` mit "Keine Aenderung noetig".
Ausserdem werden die logischen CPUs jetzt von der Zielinstanz gelesen (`sys.dm_os_sys_info`) statt vom lokalen Rechner per WMI; bei Remote-Aufruf lag die MAXDOP-Empfehlung sonst auf der CPU-Zahl
des Admin-Rechners. Live gegen SQL Server 2022 (DEV01, Windows PowerShell 5.1) geprueft: kein Wert geaendert, nur MAXDOP geaendert, beide geaendert.

## [1.9.213.0] - 2026-11-03

### Behoben: Test-sqmTempDbFileCount meldete immer 1 logischen Kern

`Server.Processors` liefert in SMO eine Zahl, keine Collection. `($server.Processors | Measure-Object).Count` ergibt bei einer einzelnen Zahl immer 1, daher war die empfohlene
Dateianzahl auf jedem Server 1 (z.B. "empfohlen sind 1 (1 logische Kerne)" bei 4 Kernen), waehrend `Get-sqmTempDbRecommendation` und der Health-Report korrekt 4 nannten.
Jetzt wird der Wert direkt als `[int]` gelesen; der WMI-Fallback greift bei 0.

## [1.9.212.0] - 2026-11-03

### Erweitert: Invoke-sqmDatabaseStandardization - optional Accelerated Database Recovery

Neuer Schalter `-EnableAcceleratedRecovery` (Schritt 6): `ALTER DATABASE ... SET ACCELERATED_DATABASE_RECOVERY = ON`. ADR gehoert bewusst **nicht** zum Standardumfang:
es legt in jeder Datenbank einen Persistent Version Store (PVS) an, der wachsen kann, wenn eine lange Transaktion oder ein alter Snapshot die Bereinigung blockiert, und es kostet
bei update-/delete-lastigen Workloads zusaetzliche I/O. Sinnvoll fuer Datenbanken mit langen Transaktionen oder Log-Truncation-Problemen (danach `sys.dm_tran_persistent_version_store_stats`
beobachten). Ohne den Schalter aendert sich nichts, auch ein bereits eingeschaltetes ADR bleibt unangetastet; ausgeschaltet wird es von der Funktion nie. Datenbanken mit ADR = ON
stehen als `Skipped` im Ergebnis, ebenso alle Datenbanken auf Servern vor SQL 2019 (die Spalte `is_accelerated_database_recovery_on` wird dort gar nicht erst abgefragt). `-WhatIf`
wird beachtet; AG-Secondaries, Offline- und Read-only-Datenbanken werden wie bisher uebersprungen. 5 neue Unit-Tests. Live unter Windows PowerShell 5.1 gegen SQL Server 2022
geprueft (WhatIf, einschalten, zweiter Lauf = Skipped, Lauf ohne Schalter = keine ADR-Zeile).

## [1.9.211.0] - 2026-11-02

### Neu: Copy-sqmBackupToArchive

Kopiert die Monats- oder Jahresendbackups in ein Archivverzeichnis. Je Datenbank wird in der Backup-Historie das letzte Full-Backup des zuletzt
abgeschlossenen Monats (`-Period Month`) bzw. Jahres (`-Period Year`) gesucht, bezogen auf `-ReferenceDate` (Standard heute: am 3. Dezember ist es der November),
und alle zugehoerigen Dateien (auch alle Stripes) werden nach `<Ziel>\<JJJJ>\<JJJJ-MM>\<Datenbank>\` bzw. `<Ziel>\<JJJJ>\<Datenbank>\` kopiert.
Always On: die Historie wird von ALLEN Replikaten gelesen (aus `sys.availability_replicas`), je Datenbank gilt das juengste Backup, gleich auf welchem Knoten es lag, und die
Dateien werden ueber die Admin-Freigabe des schreibenden Knotens geholt. Ist ein Replikat nicht lesbar, bricht die Funktion ab, statt aus unvollstaendiger Historie ein aelteres
Backup zu waehlen. Kopiert wird mit robocopy `/XO`, ohne `/MIR` und `/PURGE`: im Archiv wird nie etwas geloescht oder ueberschrieben, wiederholte Laeufe sind harmlos (taeglicher
Job genuegt). Backups auf Band, TSM/VDI oder URL stehen als `Skipped` im Ergebnis, Online-Benutzerdatenbanken ohne Full-Backup im Zeitraum als `NoBackup`. Im Agent-Job per
`New-sqmAgentCommandJob` mit `PrimaryOnly = $true` einrichten. 12 Unit-Tests. Live gegen den SQL-Server-2025-Container geprueft (msdb-Abfrage, gestripetes Backup mit 2 Dateien,
Month und Year, NoBackup); der Dateikopierschritt nutzt denselben Helfer wie `Copy-sqmBackupToAgPeer`. Noch nicht gegen ein echtes AG-Paar gelaufen. Die Aufbewahrung im Archiv
(Loeschen alter Jahre) ist bewusst nicht Teil der Funktion.

## [1.9.210.0] - 2026-11-02

### Neu: Copy-sqmBackupToAgPeer

Kopiert knoten-lokale Backups auf denselben Pfad der anderen Always-On-Replikate, damit nach einem Failover (z. B. Patch-Wochenende) auch der neue
Primary die Dateien hat. Gedacht fuer Faelle wie anonymisierte Datenbanken, die ein anderes Team ueber den Listener abholt, waehrend die Ablage lokal
auf dem jeweiligen Primary liegt. Der Aufrufer gibt nur das Quellverzeichnis an: die Partner-Server werden aus `sys.availability_replicas` gelesen
(Instanzteil entfernt, lokales Replikat nicht dabei), das Ziel ist die Admin-Freigabe des Partners mit gleichem Pfad (`G:\Backup\Anonym` ->
`\<Partner>\G$\Backup\Anonym`). Kopiert wird per robocopy mit `/XO`, bewusst ohne `/MIR` und `/PURGE`: ein neuerer Stand auf dem Partner wird nie
ueberschrieben oder geloescht. Der Standardfilter `*.bak` laesst `.tmp`-Dateien eines noch laufenden Backups aus. Robocopy-Exitcodes ab 8 gelten als Fehler;
mit `-EnableException` (im Agent-Job automatisch) wirft die Funktion erst nach dem letzten Partner, ein Fehler bei einem Partner stoppt die anderen nicht.
Im Agent-Job mit `New-sqmAgentCommandJob ... PrimaryOnly = $true` als Step nach dem Backup und als Nachhol-Job (Sa/So frueh) einrichten; auf einem
Secondary tut der Step nichts. Neuer privater Helfer `Invoke-sqmRobocopy` (mockbar). 12 Unit-Tests. Live unter Windows PowerShell 5.1 geprueft: neuere Datei
auf dem Ziel bleibt erhalten, `.tmp` wird nicht kopiert, Dateien nur auf dem Ziel bleiben liegen, zweiter Lauf kopiert nur das Neue. Noch nicht gegen ein echtes
AG-Paar gelaufen (Partner-Ermittlung und Admin-Freigabe sind nur gemockt bzw. gegen localhost geprueft).

## [1.9.209.0] - 2026-11-02

### Geaendert: Standard-Logpfad liegt auf dem Installationslaufwerk des SQL Servers

Der Standard fuer `LogPath` und `OutputPath` war `C:\System\WinSrvLog\MSSQL`. Auf C:\System duerfen nur Administratoren und SYSTEM schreiben,
das Dienstkonto des SQL Agents (bei AGs ein anderes als der Installateur) bekam dort "Keine Schreibrechte" und Agent-Jobs konnten weder loggen
noch Reports ablegen. Der Agent darf auf die Laufwerke des SQL Servers immer schreiben, deshalb gilt jetzt `<Laufwerk der SQL-Installation>:\sqm\Log`
und `<Laufwerk>:\sqm\Output`. Das Laufwerk kommt aus `SQLPath` der Standardinstanz (sonst der ersten Instanz) in der Registry, ohne SQL-Server-
Installation das Systemlaufwerk. Ein in `config.json` stehender alter Standard `C:\System\WinSrvLog\MSSQL` wird nicht mehr uebernommen (er stand dort meist
nur, weil Set-sqmConfig den Standard mitgeschrieben hat). Bewusst gesetzte andere Pfade und das Standort-Profil gelten weiter. Bereits vorhandene
Logs bleiben am alten Ort liegen.

### Behoben: Standard-Job (AgLoginSync) bei Anlage auf einem anderen Server

- `New-sqmAgentCommandJob` schrieb den Wrapper und die Parameterdatei (.clixml) immer auf den lokalen Rechner. Bei einer Remote-Anlage fehlte die
  Datei dort, wo der Agent den Step ausfuehrt. Jetzt wird der Zielserver aus der Instanz ermittelt und die Datei ueber die Admin-Freigabe (C$)
  auf diesen Server geschrieben. Ist das Modul dort nicht installiert, kommt eine klare Fehlermeldung. Gegen DEV01 getestet (Dateien liegen
  dort, Testjob wieder entfernt).
- Der Name der Parameterdatei enthaelt jetzt den Instanznamen (`<Job>_<Instanz>_<Step>.clixml`). Zwei Instanzen auf einem Server mit gleichem
  Jobnamen ueberschrieben sich vorher gegenseitig die Datei. Bestehende Jobs behalten ihren alten Dateinamen; beim Neuanlegen mit -Force wird der
  neue verwendet.

### Umbenannt: New-sqmAutoLoginSyncJob -> New-sqmAlwaysOnLoginSyncJob

Der Name verriet nicht, dass der Job nur fuer Always On gilt (Union-Sync ueber AG-Replikate, Failover-Alert 1480). Die Funktion steht jetzt unter
dem neuen Namen in der Kategorie Always On & Availability Groups, der alte Name bleibt als Alias erhalten.
Hinweis: pro Instanz kann nur ein Alert auf Meldung 1480 existieren. Bei zwei AGs auf einer Instanz braucht der zweite Job einen eigenen
`-JobName`; den Alert teilen sich beide nicht (der zweite meldet "Occupied").
## [1.9.208.0] - 2026-11-02

### Behoben: GUI zeigte bei Zahlenparametern einen "Browse..."-Button

Die GUI (`Show-sqmToolGui`) erkannte Datei-Parameter allein am Namen (endet auf `File`/`Files`) und bot dafuer einen Datei-Dialog an,
ohne den Typ zu pruefen. Dadurch bekamen auch Zahlenparameter einen sinnlosen Browse-Button: `-MaxLogFiles` (Get-sqmMemoryDump),
`-MaxFiles` (Test-sqmTempDbFileCount), `-MaxRolloverFiles` (Invoke-sqmExtendedEvents) und `-CheckTempDbMaxFiles` (Set-sqmConfig). Der
Dialog gilt jetzt nur noch fuer Text- und Textarray-Parameter wie `-BackupFile`/`-BackupFiles`. Ueber alle Funktionen geprueft: das waren
die einzigen vier Zahlenparameter mit diesem Namensmuster. Die GUI selbst wurde nicht gestartet, die Aenderung ist per Parse-Pruefung unter
Windows PowerShell 5.1 und die Parameterliste abgesichert.
## [1.9.207.0] - 2026-11-02

### Neu: Get-sqmMemoryDump listet SQL-Server-Speicherabbilder und ermittelt nach Moeglichkeit den Grund

Ein Memory Dump (SQLDump<n>.mdmp) ist gross, und der Anlass ist ihm von aussen nicht anzusehen. Bisher blieb nur, den Errorlog von Hand
nach dem Zeitpunkt zu durchsuchen.

- Liest die Abbilder aus `sys.dm_server_memory_dumps` (Datei, Zeitpunkt, Groesse, `-Days` begrenzt) und wertet je Abbild den Errorlog kurz
  vor dem Schreiben aus: Fehlernummern, Exception Code und -Adresse, Modul (z.B. `sqllang+0x...`), SPID und Input Buffer des ausloesenden
  Befehls.
- Ordnet den Anlass ein (`Type`): Assertion, AccessViolation, NonYieldingScheduler, DeadlockedSchedulers, StackOverflow, OutOfMemory,
  LatchTimeout, Corruption, WorkingSetTrimmed, Manual (z.B. `DBCC STACKDUMP`), sonst Unknown. Dazu ein kurzer `Hint`, was als Naechstes
  zu pruefen ist, und `ProductVersion` fuer den Patchstand.
- Anker ist der Erstellzeitpunkt des Abbilds. Aeltere Builds nennen die Datei zusaetzlich im Errorlog ("Stack Dump being sent to
  ...SQLDump<n>.txt"), das wird zur Verfeinerung genutzt. SQL Server 2025 schreibt diese Zeile nicht mehr; ein erster Entwurf, der sich auf
  sie verliess, fand dort keinen Eintrag und wurde erst durch den Live-Test mit einem echten Abbild korrigiert.
- Eine Ersteinschaetzung aus dem Errorlog, keine Analyse des Abbilds: die Ursache im Code von SQL Server braucht das Abbild selbst
  (Microsoft Support, WinDbg). Ist der Errorlog nicht lesbar oder schon rotiert, bleibt der Grund `Unknown`, Datei, Zeit und Groesse
  stehen trotzdem im Ergebnis.
- 9 Unit Tests (gemockt). Live gegen SQL Server 2025 mit einem echten Abbild aus `DBCC STACKDUMP` unter Windows PowerShell 5.1 geprueft:
  als Manual mit SPID erkannt. Nicht geprueft: echte Absturzdumps (Access Violation, Assertion, Non-yielding) und Windows-Errorlogs; die
  Einordnung dafuer stuetzt sich auf die dokumentierten Meldungstexte und die gemockten Tests.
## [1.9.206.0] - 2026-11-02

### Neu: Set-sqmTempDbFileSize gleicht die TempDB-Datendateien auf eine Groesse an

SQL Server verteilt Allokationen proportional zum freien Platz der Dateien. Ist eine TempDB-Datei groesser als die anderen, bekommt sie
den Grossteil der Last, und die zusaetzlichen Dateien entlasten die Allocation-Seiten nicht wie erwartet. `Test-sqmTempDbFileCount`
und `Get-sqmTempDbRecommendation` meldeten ungleiche Groessen bisher nur, angleichen liess sich das nicht.

- Zielgroesse ist standardmaessig die groesste vorhandene Datei (`-TargetSizeMB` setzt eine groessere). Es wird nur vergroessert, online
  und als Startgroesse gespeichert; verkleinert wird bewusst nicht, die Logdatei bleibt unberuehrt.
- Vor der ersten Aenderung wird geprueft, ob ein `MAXSIZE` unter der Zielgroesse liegt und ob der freie Platz je Laufwerk reicht. Trifft
  eines zu, bricht die Funktion ab, ohne etwas zu aendern, damit TempDB nicht halb angeglichen bleibt. Fehlt `VIEW SERVER STATE` fuer den
  Platzcheck, wird er mit Warnung uebersprungen.
- `-FileGrowthMB` setzt zusaetzlich eine einheitliche Autogrowth-Schrittweite. Ohne den Parameter wird ein Unterschied nur gemeldet.
- `SIZE` und `FILEGROWTH` gehen in getrennten Anweisungen raus: `MODIFY FILE` akzeptiert nur eine Eigenschaft je Anweisung. Das hat erst der
  Live-Test gezeigt, die erste Fassung kombinierte beides und scheiterte.
- Unterstuetzt `-WhatIf`/`-Confirm`. Rueckgabe je Datei: alte/neue Groesse, alte/neue Schrittweite, Status (`Changed`, `Unchanged`, `WhatIf`, `Failed`).
- 8 Unit Tests. Live gegen SQL Server 2025 (Container, 8 Dateien) unter Windows PowerShell 5.1 geprueft: Abbruch bei MAXSIZE und bei zu wenig
  Platz ohne Aenderung, `-WhatIf`, Angleichen mit `-FileGrowthMB`, zweiter Lauf ohne Aenderung, zu kleine Zielgroesse. Nicht geprueft: ein
  Windows-Server mit TempDB auf einem eigenen Laufwerk.
- Quality-Baseline: PublicWithoutTest 73 -> 72 (durch einen frueheren Test, hier nachgezogen).
## [1.9.205.0] - 2026-11-02

### Behoben: Nach Install.cmd meldete das Modul sofort "Neue Version" und installierte erneut

Zwei Ursachen, beide behoben:

- Aeltere `Set-sqmConfig`-Staende schrieben die komplette Konfiguration in die `config.json`, auch `ModuleVersion`. Der Import legte
  diesen alten Wert ueber die Version aus dem Manifest. Das Modul hielt sich fuer veraltet (z.B. 1.9.10.0), bot bei jedem Start ein
  Update an, und das Update half nie, weil die Version weiter aus der `config.json` kam. `ModuleVersion` wird jetzt aus der
  `config.json` nicht mehr gelesen, die Version kommt immer aus dem Manifest. Eine vorhandene alte Datei muss nicht bereinigt werden.
- `Install.ps1` importiert das Modul in Schritt 6, bevor die Installationsquelle gespeichert ist (Schritt 6a). Die Update-Pruefung
  lief dort mit der Fallback-Kette gegen PSGallery/GitHub und konnte direkt nach der Installation ein Update anbieten oder (Modus
  `Auto`) installieren. Der Installer unterdrueckt die Pruefung jetzt waehrend seines Imports und setzt den Pruefzeitstempel, damit
  auch der erste Start danach nicht sofort pruefen muss.
- Neue Unit Tests `ModuleVersionConfig.Tests.ps1`. Die Ursache wurde mit einer `config.json` mit `ModuleVersion = 1.9.10.0` unter
  Windows PowerShell 5.1 nachgestellt (vorher 1.9.10.0, nachher 1.9.204.0). Nicht geprueft: ein kompletter Install.cmd-Lauf mit UAC.

## [1.9.204.0] - 2026-11-02

### Geaendert: Invoke-sqmRestoreDatabase findet das letzte Backup auch auf einem AG-Secondary

Ohne `-BackupFile`/`-BackupFiles` wurde die Backup-Historie nur auf der Einstiegs-Instanz gelesen. Bei einer AG mit Backup-Praeferenz
"Secondary" liegen Full (COPY_ONLY) und Logs in der msdb des Secondary; der Restore nahm dann einen alten Stand oder fand nichts.

- Ist die Datenbank in einer AG, wird die Historie auf allen Replikaten gelesen (inkl. COPY_ONLY) und die Kette ueber die LSNs
  gebaut: neuestes Full, passendes Diff (DatabaseBackupLsn = CheckpointLsn des Fulls), lueckenlose Logs. Dasselbe Log in mehreren
  Historien zaehlt einmal, das der Arbeits-Instanz (Primary) gewinnt. Eine Log-Luecke beendet die Kette mit Warnung.
- Dateien eines anderen Replikats werden als Admin-Share angesprochen (`\\Replikat\G$\...`); das Dienstkonto der Primary braucht dort
  Leserechte. Ein nicht erreichbares Replikat ist nur eine Warnung.
- Mit `-BackupFile`/`-BackupFiles` entfaellt die Suche. Ohne AG verhaelt sich die Funktion wie bisher.
- Neu: private Funktion `Get-sqmRestoreChainFromReplica`, 5 Unit Tests (gemockte Historie). Nicht geprueft: echte AG mit Secondary-Backups
  und der Zugriff der Primary auf den Admin-Share.

## [1.9.203.0] - 2026-11-02

### Neu: Get-sqmTsmConfiguration wertet Include/Exclude-Dateien aus und erzeugt einen HTML-Report

Die dsm.opt verweist per `INCLEXCL` auf eine ausgelagerte Datei (z.B. `ie_dsm.opt`). Die Funktion las bisher nur die dsm.opt, und weil
die Optionen in einer Hashtable landeten, ging bei mehrfach vorkommendem `INCLEXCL` alles bis auf den letzten Eintrag verloren.
Die Rueckgabe war als Objekt mit Hashtable und Rohzeilen kaum lesbar.

- Alle `INCLEXCL`/`INCLEXCL.*`-Optionen werden verfolgt, relative Namen gegen das Verzeichnis der Optionsdatei aufgeloest, bei
  `-ComputerName` ueber den Admin-Share (mit `-Credential` wie bei der dsm.opt). `-InclExclPath` uebersteuert die Auswertung.
- Regeln (`INCLUDE`, `EXCLUDE`, `EXCLUDE.DIR`, `INCLUDE.FILE` usw.) werden mit Zeilennummer, Muster in Anfuehrungszeichen und
  Managementklasse geparst. Sonstige Zeilen der Include-Datei erscheinen als `OTHER`.
- Eine nicht lesbare Include-Datei bricht nicht mehr ab: `Found = $false` mit `ErrorMessage`, der Report weist sie rot aus.
- Neue Rueckgabe-Eigenschaften: `OptionList` (alle Optionen in Dateireihenfolge, auch doppelte), `InclExclFiles`, `InclExclRules`,
  `ComputerName`, `ReportFile`. Bestehende Eigenschaften bleiben unveraendert.
- Neu: HTML- und TXT-Report (`-OutputPath`, Standard `<Ausgabepfad>\Get-sqmTsmConfiguration`, `-NoOpen`, `-NoReport`) mit Kacheln
  (Server, Port, Knoten, Dateien, Regelanzahl), Hinweisen, Verbindungsoptionen, Regeltabelle je Datei und allen Optionen.
  Das Kennwort wird im Report immer maskiert; ein Klartext-`PASSWORD` in der dsm.opt wird als Hinweis genannt.
- Neue Unit Tests `TsmConfiguration.Tests.ps1` (6 Tests). Mit einer echten dsm.opt/ie_dsm.opt unter Windows PowerShell 5.1 geprueft.
  Nicht geprueft: Remote-Zugriff ueber `-ComputerName`/`-Credential` auf die Include-Datei.
## [1.9.202.0] - 2026-11-01

### Neu: Config Drift - alle Konfigurationsoptionen und Trace Flags, Baselines ueber die Zeit

Anlass war der Artikel "Config Drift" auf sqlserverscience.com. `Compare-sqmServerConfiguration` verglich bisher nur eine feste
Handvoll sp_configure-Werte; Optionen wie Ad Hoc Distributed Queries, filestream access level oder backup compression default
fielen durch, und einen gespeicherten Zustand zum Vergleichen ueber die Zeit gab es nicht.

- `Compare-sqmServerConfiguration -AllConfigOptions`: vergleicht die komplette `sys.configurations` (auch advanced) und die
  globalen Trace Flags. Verglichen wird `value_in_use`; weicht der konfigurierte Wert vom aktiven ab, kommt eine Zeile
  "ausstehend" (RECONFIGURE bei dynamischen, Neustart bei nicht dynamischen Optionen). Sicherheitsrelevante Optionen
  (xp_cmdshell, Ole Automation Procedures, Ad Hoc Distributed Queries, clr enabled, clr strict security,
  cross db ownership chaining, scan for startup procs, external scripts enabled) sind bei Abweichung Critical.
  Neue Kategorien `ConfigOption` und `TraceFlag` im Report; die schon in der Instance-Kategorie geprueften Optionen
  erscheinen nicht doppelt.
- Neu: `Save-sqmConfigBaseline` speichert alle Optionen und globalen Trace Flags mit Metadaten (Server, Version, Zeitpunkt, Label)
  als JSON. Die Hauptversion steht im Dateinamen: pro Hauptversion eine Baseline fuehren.
- Neu: `Compare-sqmConfigBaseline` prueft eine Instanz (`-SqlInstance`) oder eine zweite Baseline (`-ComparePath`, z.B. vor und
  nach einem Patch) gegen eine Baseline. Kein Drift = leere Rueckgabe plus Report "Kein Drift gefunden". TXT- und HTML-Report.
- Optionen, die nur in einer der beiden Hauptversionen existieren, gelten nicht als Drift (Warnung bei unterschiedlicher Version).
  Ignoriert werden immer `version high part of SQL Server`, `version low part of SQL Server` (aendern sich mit dem Build) und
  `show advanced options` (reiner Anzeigeschalter); weitere ueber `-IgnoreOption` (Wildcards).
- Ausstehend wird nur gemeldet, wenn sich der Pending-Zustand zwischen den Seiten unterscheidet. SQL Server zeigt z.B. bei
  `min server memory (MB)` dauerhaft konfiguriert 0 / aktiv 16; das ist normal und war im ersten Entwurf ein Fehlalarm.
- Nicht abgedeckt: Datenbankoptionen (dafuer `-CompareDatabases` bzw. `Export-sqmDatabaseSettings`), Startparameter und
  Einstellungen, die nur ueber ALTER SERVER CONFIGURATION existieren. Trace Flags brauchen VIEW SERVER STATE
  (ab SQL Server 2022 VIEW SERVER PERFORMANCE STATE); fehlt das Recht, werden sie uebersprungen statt als Drift gemeldet.
- Live gegen SQL Server 2022 (DEV01) unter Windows PowerShell 5.1 geprueft: Selbstvergleich 0 Zeilen, nicht dynamische Option mit
  ausstehender Aenderung (`user connections`) und globales Trace Flag 3226 werden erkannt, nach Zuruecksetzen wieder 0 Zeilen.
  Der Vergleich ueber zwei Hauptversionen ist nur per Unit Test geprueft, nicht live.
- Neue Unit Tests `ConfigBaseline.Tests.ps1` (14 Tests). Ein Test deckte auf, dass der Ignore-Name `version high part`
  den echten Optionsnamen `version high part of SQL Server` nicht traf (jetzt mit Wildcard).

## [1.9.201.0] - 2026-11-01

### Fix: SSRS-Konfiguration funktioniert jetzt fuer SSRS 2017+ und Power BI Report Server (PBIRS)

Live gegen SSRS 2022 (16.0.9760) und Power BI Report Server 1.25 (15.0.1120) geprueft.

- `Set-sqmSsrsConfiguration` und `Set-sqmSsrsHttpsCertificate` riefen die WMI-Methoden des Report Servers per `-ClassName`
  (statisch) auf. Der Provider kennt nur Instanzmethoden und antwortete mit "allgemeiner Fehler" bzw. "Parameter ungueltig".
  Aufruf jetzt per `-InputObject`.
- `Set-sqmSsrsConfiguration`: Ohne `-InstanceName` wird die Instanz automatisch erkannt (`RS_SSRS`, `RS_PBIRS`, `RS_MSSQLSERVER`);
  bei mehreren Instanzen kommt eine klare Meldung. Kurze Namen (`PBIRS`) werden zu `RS_PBIRS` ergaenzt. Der alte Standard
  `MSSQLSERVER` zeigte auf einen Namespace, den es bei SSRS 2017+ nicht gibt.
- URLs: `ReserveURL` bekommt nur noch `http://+:Port`; der Pfad wird ueber `SetVirtualDirectory` gesetzt.
- Datenbank anlegen: WMI-Parameter heissen `IsSharePointMode`, `UserName` und `IsWindowsUser` (zuvor falsche Namen); `SetDatabaseConnection`
  bekommt `Encrypt`.
- `-DatabaseAuthType SQL`: Die SQL-Anmeldung wird jetzt an `Invoke-DbaQuery` weitergereicht (zuvor Windows-Anmeldung) und das
  Rechte-Skript wird fuer den SQL-Login erzeugt. Ein Verbindungsfehler bei der Datenbankpruefung wird gemeldet statt als
  "Datenbank nicht vorhanden" gewertet.
- `Install-sqmSsrsReportServer`: Standard-Instanzname entfernt (Autoerkennung). Hilfe nennt PBIRS; die Installation selbst mit
  `PowerBIReportServer.exe` ist nicht getestet.
- Neue Unit Tests `Set-sqmSsrsConfiguration.Tests.ps1`.
- `Invoke-sqmSsrsMigration` (SSRS 2022 nach PBIRS) und die 22 Berichte aus ReportServerCheck liefen ohne Aenderung auf PBIRS.

## [1.9.200.0] - 2026-11-01

### Fix: Invoke-sqmHealthReport Detail-Links im CentralPath

- Die Detail-Links (`Details/...html`) im `index.html` sind relativ und liefen im CentralPath ins Leere, weil dort nur
  `index.html` lag. Der komplette Report-Ordner inklusive `Details` wird jetzt in den CentralPath kopiert.
- Der Bericht enthaelt einen Hinweis: ein ZIP vor dem Oeffnen vollstaendig entpacken, `index.html` nicht direkt aus dem ZIP oeffnen.

## [1.9.199.0] - 2026-11-01

### Neu: `Get-sqmAgRedoDiagnosis` (warum holt das Secondary nicht auf?)

- Fuer Replikate mit grosser Redo-Queue bei kleiner Send-Queue: sammelt `-SampleSeconds` (Standard 60) lang alle Redo-Threads
  (`DB STARTUP`, `PARALLEL REDO*` aus `sys.dm_exec_requests`: Status, Wait, Blocker, CPU-Delta), Redo-Queue und -Rate je
  Datenbank, runnable Tasks je Scheduler und die Wait-Statistik-Differenz (Redo-, I/O- und Scheduler-Waits).
- Liefert je Datenbank ein Urteil: `BlockedByQuery`, `SingleThreadedRedo`, `SchedulerPressure`, `PageReadIO`, `LogReadIO`,
  `TransactionDependency`, `DispatchBound`, `WorkerSkew`, `ApplyCpuBound`, `RedoIdle` (daneben `Suspended`, `NoRedoTask`,
  `NoBacklog`, `Inconclusive`), dazu `Evidence` (die Zahlen), `Recommendation`, Queue-Trend und geschaetzte Abbauzeit.
- Das Urteil ist eine Heuristik aus Stichproben, kein Beweis; die Zahlen in `Evidence` dienen zur Gegenpruefung.
- Entscheidungslogik als eigene Funktion `Get-sqmAgRedoVerdict` (privat, einzeln getestet).

## [1.9.198.0] - 2026-10-31

### Neu: TSM-Options-Datei mit abweichendem Namen (nicht nur `dsm.opt`)

- **Pfadsuche** (`_FindDsmOptPath`, genutzt von `Get-sqmTsmConfiguration`, `Invoke-sqmTsmConfiguration`,
  `Test-sqmTsmConnection`): Der Name der Options-Datei wird zuerst aus den TSM-Diensten (Scheduler, CAD, Journal)
  gelesen, und zwar aus `-optfile=` im `ImagePath` und aus einem Registry-Wert `optfile` unter `Parameters`.
  Danach folgen `DSM_DIR`, `DSM_CONFIG`, die BackupClient-Registry und die Standardpfade. Gibt es dort keine
  `dsm.opt`, wird eine beliebige `*.opt` im baclient-Verzeichnis gewaehlt, die `TCPServeraddress` enthaelt
  (`ie_*`, `incl*`, `excl*` werden uebersprungen). Lokal und remote.
- **`Test-sqmTsmConnection`:** uebergibt die ermittelte Datei per `-optfile` an `dsmadmc` (vorher wurde immer die
  Standard-`dsm.opt` gelesen). Neues Feld `DsmOptPath` im Ergebnis. Das Kennwort steht nicht mehr im
  VERBOSE-Log der `dsmadmc`-Kommandozeile.
- **`Invoke-sqmTsmConfiguration`:** Ein relativer `INCLEXCL`-Wert (nur Dateiname) wird im Verzeichnis der
  Options-Datei aufgeloest, nicht im Arbeitsverzeichnis.

### Fehler behoben: `Get-sqmTsmConfiguration -Credential` bei Remote-Rechnern

- Das Aufteilen des UNC-Pfads (`-split ''`) war ein ungueltiger Regex und brach den Zugriff mit `-Credential`
  ab. Der Share wird jetzt korrekt ermittelt.

## [1.9.197.0] - 2026-10-30

### Fehler behoben: `Get-sqmTsmConfiguration` scheiterte mit `_ReadRemoteFile`

- Die Funktion rief die nicht vorhandene Hilfsfunktion `_ReadRemoteFile` auf und meldete
  "Fehler beim Lesen der dsm.opt". Die Datei wird jetzt direkt gelesen, bei Remote-Rechnern ueber den
  Admin-Share (`_ToUncPath`), mit `-Credential` ueber ein temporaeres PSDrive.

## [1.9.196.0] - 2026-10-30

### Neu: `Get-sqmIndexHealth` und `Get-sqmStatisticsHealth` (Zustand von Indizes und Statistiken)

- **`Get-sqmIndexHealth`** zeigt je Index (bei partitionierten je Partition) Zeilen, Seiten, Groesse, Fragmentierung
  (Columnstore: Anteil geloeschter Zeilen), Fuellfaktor, Lese-/Schreibzugriffe und einen Status
  (`Ok`, `Reorganize`, `Rebuild`, `Small`, `Disabled`, `NotMeasured`). Schwellen und Regeln wie in
  `Invoke-sqmIndexOptimize`. `-SkipFragmentation` liest nur Metadaten, `-OnlyProblems`, `-Summary` (eine Zeile je DB).
- **`Get-sqmStatisticsHealth`** zeigt je Statistik Zeilen, Stichprobe, Aenderungen seit dem letzten Update, Schwelle,
  Alter, NORECOMPUTE und die Datenbank-Einstellungen (AUTO_UPDATE_STATISTICS, ASYNC, AUTO_CREATE). `NeedsUpdate`
  entscheidet nach derselben Regel wie `Invoke-sqmUpdateStatistics` (gemeinsame Hilfsfunktion
  `Get-sqmStatisticsDecision`). Ebenfalls `-OnlyProblems` und `-Summary`.
- Beide schreiben standardmaessig CSV + HTML nach `<OutputPath>\IndexHealth` bzw. `\StatisticsHealth`
  (`-OutputPath ''` unterdrueckt das).

### Neu: Rueckmeldungen waehrend des Laufs in `Invoke-sqmIndexOptimize` und `Invoke-sqmUpdateStatistics`

- Fortschrittsbalken (je Datenbank und je Index/Statistik) mit geschaetzter Restzeit, berechnet aus den bisher
  verarbeiteten Seiten bzw. gelesenen Zeilen.
- Konsolenzeilen: je Datenbank Anzahl der geplanten Operationen, je Objekt eine Abschlusszeile
  (`[3/42] Success REBUILD ONLINE ... in 12.3 s ETA ca. 00:03:21`), bei grossen Objekten (ab ca. 100.000 Seiten bzw.
  10 Mio. gelesenen Zeilen) zusaetzlich eine Startzeile, Zusammenfassung je Datenbank und am Ende. Die Index-Analyse
  meldet vorab, dass sie die Fragmentierung liest (kann bei grossen Datenbanken dauern).
- Ausgabe ueber den Information-Stream; `-Quiet` unterdrueckt Zeilen und Balken, `-InformationAction SilentlyContinue`
  ebenso. Bei `-WhatIf` erscheinen keine Fortschrittszeilen. Die Ergebnisobjekte sind unveraendert.
- Live gegen SQL Server 2022 (DEV01) geprueft: Abfragen der neuen Funktionen und je ein echter Lauf.

## [1.9.195.0] - 2026-10-28

### Fix: `Get-sqmOrphanedFiles` meldete bei fehlender Metadaten-Sichtbarkeit alle Dateien als verwaist

- **Abbruch statt falschem Ergebnis.** Lieferte `sys.master_files` keine Zeile fuer `master` (Login ohne
  `VIEW ANY DATABASE` / `VIEW ANY DEFINITION`), war die Menge der registrierten Pfade leer und jede Datei im
  Verzeichnis galt als verwaist (`RegisteredFiles = 0`). Jetzt bricht die Funktion mit einer klaren Meldung ab.
- **Fehler der Abfrage werden geworfen.** `Invoke-DbaQuery` laeuft mit `-EnableException`; `-ErrorAction Stop`
  warf nicht und das Ergebnis wurde stillschweigend `$null`.
- Ursache auf dem betroffenen Server noch nicht bestaetigt.

## [1.9.194.0] - 2026-10-27

### Fix: `Invoke-sqmCollationChange` aenderte die Collation auf SQL Server 2019 nicht

- **Der Aufruf von `sqlservr.exe` entspricht jetzt dem funktionierenden manuellen Weg.** Mit `-m -T4022 -T3659 -q`
  allein startete SQL Server 2019 (15.0.4490.9) nur normal im Single-User-Modus und fuehrte keinen Rebuild aus;
  die Collation blieb unveraendert. Das Tool ruft jetzt `sqlservr.exe -c -m -T4022 -T3659 -s <Instanz> -q<Collation>`
  auf (Instanzname aus `-SqlInstance`, bei Standardinstanz `MSSQLSERVER`).
- Auf dem Zielserver noch nicht live bestaetigt; die Verifikation am Ende meldet weiterhin, falls die Collation
  unveraendert bleibt.

## [1.9.193.0] - 2026-10-27

### Fix: `Invoke-sqmCollationChange` brach nach dem Pre-Flight ohne brauchbare Meldung ab

- **Kopie der Rollback-Datei in den `CentralPath`.** Der Code haengte den lokalen Laufwerkspfad (`C:\...`) an
  den `CentralPath` an (`\share\C:\...`) und warf "Laufwerk nicht gefunden". Die Rollback-Datei war da schon
  geschrieben, die Collation-Aenderung kam nie in Gang. Jetzt kopiert `Copy-sqmToCentralPath` flach und warnt nur.
- **Dienst bleibt nicht mehr gestoppt.** Faellt die Funktion nach `Stop-Service` aus, wird ein uebrig gebliebener
  `sqlservr.exe` (-m) beendet und der Dienst wieder gestartet. Die Fehlermeldung nennt das; gelingt der Start
  nicht, steht dort ein deutlicher Hinweis.
- Die ausgeloeste Ausnahme enthaelt jetzt die ergaenzte Meldung (vorher der Rohtext).

## [1.9.192.0] - 2026-10-27

### Neu: AG-Login-Sync uebernimmt geaenderte Passwoerter

Seit 1.9.191.0 ergaenzt `Sync-sqmLoginsToAlwaysOn -SyncMode Union` fehlende Logins in jede Richtung, meldete
ein auf einem Replikat geaendertes Passwort aber nur. Nach einem Failover scheiterte die Anwendung dann am
alten Passwort auf dem neuen Primary.

- **Neuer Parameter `-HashChange`, Default `Newest`.** Gleicher SQL-Login, gleiche SID, anderer Passwort-Hash:
  das zuletzt gesetzte Passwort wird auf die anderen Replikate uebernommen, per
  `ALTER LOGIN ... WITH PASSWORD = <hash> HASHED`, ohne DROP. `-HashChange Report` meldet nur.
- **Erkannt wird eine Aenderung an `PasswordLastSetTime`, nicht am Hash.** Der Snapshot
  (`master.dbo.sqmLoginSyncState`, neue Spalte `pwd_set_utc`, wird bei bestehenden Tabellen ergaenzt)
  merkt sich den Zeitpunkt pro Replikat in UTC. Grund, live nachgewiesen: SQL Server 2025 speichert
  Passwoerter im neuen Format `0x0300` und schreibt einen per `HASHED` gesetzten `0x0200`-Hash bei der
  naechsten Anmeldung ins neue Format um, ohne `PasswordLastSetTime` zu aendern. Gleiche Passwoerter haben
  dann auf 2022 und 2025 verschiedene Hashes. Ein reiner Hash-Vergleich haette bei gemischten Versionen
  (Rolling Upgrade) bei jedem Lauf hin und her geschrieben.
- Ohne erkannte Aenderung (z. B. erster Lauf nach dem Update) wird nur bei gleichem Hash-Format verglichen.
  Unterschiedliche Formate ohne neue Aenderung gelten als gleich und loesen nichts aus.
- **Ein `0x0300`-Hash wird nie auf ein Replikat vor SQL Server 2025 geschrieben**: Meldung (Event 9004),
  das Passwort muss dort von Hand gesetzt werden.
- `HASHED` ist mit `CHECK_POLICY = ON` nicht erlaubt. `CHECK_POLICY` und `CHECK_EXPIRATION` werden fuer die
  Aenderung abgeschaltet und danach auf den vorherigen Stand gesetzt, auch im Fehlerfall. Auf dem Ziel
  beginnt die Ablauffrist (`CHECK_EXPIRATION`) dadurch neu.
- Zwei konkurrierende Aenderungen mit weniger als 60 Sekunden Abstand: Gewinner unklar, nur Meldung.
- Vor jeder Uebernahme schreibt der Sync pro Ziel ein Rollback-Skript mit den alten Hashes
  (`LoginBackup_PasswordRollback_<Replikat>_<Zeit>.sql` unter `-BackupPath`, Aufbewahrung ueber
  `-BackupRetentionDays`). Eine konfigurierte Policy (`DefaultPolicy`) wird wie beim Kopieren kurz deaktiviert.
- Der Standard-Job `AgLoginSync` uebernimmt Passwortaenderungen damit automatisch, auch direkt nach einem
  Failover (Alert 1480). Bestehende Jobs brauchen keine Neuinstallation.

### Fix: Neu angelegter Login wurde als geloescht behandelt

Wurde ein Login auf allen Replikaten geloescht und vor dem naechsten Sync auf einem neu angelegt, hielt der
Sync ihn fuer den geloeschten (Tombstone) und verteilte ihn nicht. Tombstones gelten jetzt nur bei gleicher
SID; ein neu angelegter SQL-Login hat eine neue SID und wird normal verteilt.

**Getestet:** live gegen SQL Server 2022 und 2025 (Windows PowerShell 5.1): Aenderung auf Primary und auf
Secondary uebernommen, Anmeldung mit neuem Passwort, altes abgelehnt, `CHECK_POLICY`/`CHECK_EXPIRATION`
wiederhergestellt, Rollback-Skript, Folgelauf nach Umschreibung auf `0x0300` ohne Aktion, `0x0300` nicht auf
2022, `-HashChange Report`, Aenderungen unter 60 s, `-WhatIf`, neu angelegter Login nach Loeschung.

## [1.9.191.0] - 2026-10-27

### Fix: AG-Login-Sync verliert keine Logins mehr nach einem Failover

`Sync-sqmLoginsToAlwaysOn` kopierte immer vom aktuellen Primary auf die Secondaries. Logins gehoeren aber
nicht zur AG, und die Primary-Rolle sagt nichts darueber, wo ein Login zuletzt angelegt wurde. Wird ein
Login auf Knoten A angelegt und schwenkt die AG vor dem naechsten Sync auf B, liegt der Login nur noch auf
dem neuen Secondary. Der Sync auf B fand ihn nie, die Anwendung konnte sich am neuen Primary nicht anmelden.
Mit dem bisherigen Default `-Force` (DROP + CREATE) wurde ausserdem ein auf A geaendertes Passwort beim
naechsten Lauf mit dem alten Stand von B ueberschrieben.

- **Neuer Parameter `-SyncMode`, Default `Union`.** Alle Replikate werden gelesen. Ein Login, der auf
  irgendeinem Replikat existiert, wird mit SID und Passwort-Hash auf jedem Replikat angelegt, dem er fehlt,
  unabhaengig von der Primary-Rolle. Bestehende Logins werden nie geaendert, `-Force` wird in diesem Modus
  ignoriert. `-SyncMode Primary` ist das bisherige Verhalten.
- **Tombstones.** Pro Replikat liegt der zuletzt gesehene Login-Bestand in `master.dbo.sqmLoginSyncState`
  (wird beim ersten Lauf angelegt). Fehlt ein Login auf einem Replikat, auf dem er schon einmal war, wurde
  er dort geloescht: er wird nicht wiederhergestellt, sondern gemeldet. Ist er auf allen Replikaten weg,
  verschwindet der Eintrag. `-ResetTombstone '<login>'` verteilt einen solchen Login wieder.
- **Erstlauf.** Secondaries bekommen fehlende Logins wie bisher. Auf dem Primary fehlende Logins werden
  nicht kopiert, sondern als Tombstone `Baseline` gemeldet, damit frueher bewusst auf dem Primary geloeschte
  Logins nicht zurueckkommen. Nach dem ersten Lauf den Bericht pruefen.
- **Konflikte** (gleicher Name, SID / Passwort-Hash / Standard-DB / Sprache / deaktiviert unterschiedlich)
  werden nur gemeldet. Widersprechen sich die Quellen bei SID oder Passwort, wird auch nicht kopiert.
- Tombstones und Konflikte schreiben **Event 9004** (Warning, Quelle `sqmSQLTool`) ins Application Log.
  Ein nicht erreichbares Replikat wird in dem Lauf ausgelassen (Status Failed, Event 9002).
- Nie kopiert: `sa` (SID 0x01), `##MS_*` und lokale Maschinenkonten (`HOST\user` eines Replikats). Ohne
  `-IncludeSystemLogins` zusaetzlich sysadmins, `NT SERVICE\*`, `NT AUTHORITY\*`, `BUILTIN\*`.
- Primary-Modus: `LoginsCount` und `OrphansRepaired` im Ergebnis waren immer 0 (falsche Properties auf dem
  Ergebnis von `Copy-sqmLogins`) und zaehlen jetzt richtig.

### Neu: Standard-Job AgLoginSync startet nach einem Failover sofort

- `Install-sqmStandardJob -Name AgLoginSync` laeuft mit `-SyncMode Union` und legt zusaetzlich den
  Agent-Alert `<JobName> - AG failover (1480)` an. Meldung 1480 (Datenbank wechselt die AG-Rolle) startet den
  Job sofort statt erst um 02:00. 1480 kommt einmal pro Datenbank, daher 600 s zwischen den Reaktionen. Der
  Alert feuert auf altem und neuem Primary, die PrimaryOnly-Pruefung laesst nur den neuen arbeiten.
- Agent erlaubt nur einen Alert pro Bedingung: ein vorhandener 1480-Alert ohne Job bekommt den Job als
  Reaktion (Benachrichtigungen bleiben), einer mit anderem Job bleibt unveraendert und wird gemeldet
  (`AlertStatus` Occupied). `-NoFailoverAlert` laesst den Alert weg und entfernt einen eigenen alten.
- `New-sqmAutoLoginSyncJob` reicht `-NoFailoverAlert` durch.
- **Bestehende Jobs:** Sie rufen `Sync-sqmLoginsToAlwaysOn` ohne `-SyncMode` auf und laufen nach dem
  Modulupdate automatisch im Union-Modus. Fuer den Failover-Alert einmal neu anlegen:
  `Install-sqmStandardJob -Name AgLoginSync -Force` auf jedem Replikat.

**Getestet:** Union-Kern live gegen zwei SQL-Server-Instanzen (2022 und 2025, Windows PowerShell 5.1):
Erstlauf, Login vor Failover auf altem Primary angelegt, Tombstone, erledigter Tombstone, `-ResetTombstone`,
`-WhatIf`, unerreichbares drittes Replikat, Passwortkonflikt; SID und Passwort-Hash nach dem Kopieren
identisch. Alert-Anlage live gegen msdb (Created / Linked / Occupied / Removed). Nicht im Labor pruefbar:
das tatsaechliche Ausloesen des Alerts durch einen echten AG-Failover (keine Windows-AG verfuegbar).

## [1.9.190.0] - 2026-10-22

### Fix: Installation erkennt den Standort wieder (Standort-Profil auf der Freigabe)

Seit 1.9.181.0 kommt die Standorterkennung aus `sqmSQLTool.site.json`. `Install.ps1` suchte die Datei nur
direkt im Quellordner und unter `%ProgramData%\MSSQLTools`. Liegt sie dort nicht, weil eine neue
Modulversion ohne Profil auf die Freigabe kopiert wurde, lief die Installation still als neutrale
Installation durch: kein dbatools-Sideloading von der Freigabe, keine Standort-Konfiguration.

- `Install.ps1` sucht das Profil jetzt auch in **allen uebergeordneten Ordnern der Quelle**. Es reicht,
  die Datei einmal auf der Freigabe neben bzw. ueber den Modulordner zu legen; neue Modulversionen
  muessen sie nicht mehr enthalten. Ein Profil aus der Quelle gewinnt vor `%ProgramData%` und
  aktualisiert die dortige Kopie.
- `Install.ps1` meldet sichtbar, welches Profil gefunden wurde, oder **welche Pfade ohne Treffer
  geprueft wurden**, und ob die Quelle auf `Install.SourcePatterns` passt.
- `Update-sqmModule` (UNC/Verzeichnis-Quelle) uebernimmt ein Profil aus den uebergeordneten Ordnern
  der Update-Quelle in den neuen Modulordner.
- `Sign-Release.ps1` schliesst `sqmSQLTool.site.json` aus dem Release-ZIP aus.

## [1.9.189.0] - 2026-10-22

### Fix: dbatools-Fehler wurden an 120 Stellen nicht gemeldet

dbatools-Befehle werfen mit nur `-ErrorAction Stop` bei Fehlern nicht: sie schreiben eine Warnung und
liefern nichts. Live auf DEV01 (Windows PowerShell 5.1, dbatools 2.9.0) fuer Verbindungsfehler, "Job
existiert bereits", "Job/DB fehlt" bei `Invoke-DbaQuery`, `Get-DbaDatabase`, `Get-DbaAgentJob`,
`New-DbaAgentJob`, `New-DbaAgentJobStep`, `Start-DbaAgentJob`, `Remove-DbaDatabase`,
`Set-DbaDbRecoveryModel` geprueft. Der `catch` um solche Aufrufe wurde nie erreicht; ein gescheitertes
Job-Anlegen, DB-Entfernen oder Failover lief als Erfolg weiter, eine gescheiterte Abfrage als leeres Ergebnis.

Im Modul gab es 301 solche Aufrufe in 95 Dateien. 120 davon haben jetzt `-EnableException`
(direkt am Aufruf, nicht im Splat, weil `Connect-DbaInstance` den Parameter nicht kennt):

- **alle 47 Aktionen** (`New-`, `Remove-`, `Set-`, `Start-`, `Add-`, `Invoke-DbaAgFailover`, `Restore-` ...),
  z. B. Job-Erstellung in `New-sqmAgentCommandJob`, `New-sqmRestoreTestJob`, `New-sqmOlaUsrDbBackupJob`,
  DB-Entfernen in `Remove-sqmDatabaseFromAG` und `Repair-sqmAlwaysOnDatabases`, Failover in
  `Invoke-sqmServiceBrokerAlwaysOn`, `Set-sqmMaxDop`, `Set-sqmMaxMemory`;
- **alle Abfragen und Lesezugriffe mit eigenem, lokalem `try/catch`** (67): dort war ein Fehlerpfad gebaut,
  der nie lief;
- **6 Einzelabfragen ohne `try`**, deren leeres Ergebnis zu falschen Schluessen fuehrt, u. a. die
  Login-Liste in `Compare-sqmServerConfiguration` (leer = alle Logins "fehlen") und die Helfer fuer
  Host-Metriken und Trust/Isolation, deren Aufrufer einen Fallback haben, der bisher nie griff.

**Bewusst noch nicht geaendert (181):** Abfragen und Lesezugriffe innerhalb eines `try`, der die ganze
Funktion umschliesst, sowie drei Enumerationen in `Compare-sqmServerConfiguration`. Mit `EnableException`
wuerde dort ein einzelner Fehler (z. B. fehlendes Recht auf eine DMV, eine Datenbank offline) den ganzen
Bericht abbrechen statt einen Abschnitt leer zu lassen; dbatools bricht mit `EnableException` auch bei
Fehlern ab, bei denen es sonst mit dem naechsten Objekt weitermacht. Das braucht eine Entscheidung je Funktion.

### Quality Gate

- Neue Ratsche `DbaStopWithoutException` (Startwert 181): erkennt `ErrorAction Stop` ohne `EnableException`
  explizit und ueber Splats; neue Aufrufe dieser Art lassen das Gate fehlschlagen.
- `CoveragePercent` hat eine Toleranz von 1 Prozentpunkt: der Wert schwankte ohne Codeaenderung zwischen
  29,03 und 28,49 %.

Live auf DEV01 (5.1) ohne Fehler: `Compare-sqmServerConfiguration`, `Get-sqmIndexFragmentation`,
`Get-sqmLongRunningQueries`, `Find-sqmDatabaseObject`, `Export-sqmDatabaseLogins`,
`Get-sqmLinkedServerUsage`, `Get-sqmWhoIsActive`, `Invoke-sqmSetupReport`. Die Job-Funktionen sind nur per
Pester abgedeckt. Pester: alle Tests gruen.

## [1.9.188.0] - 2026-10-21

### Fix: `Invoke-sqmDeployScripts` - Wrapper-Transaktion schuetzte nicht

- **Ursache:** `BEGIN TRANSACTION`, jedes Skript und `COMMIT` liefen als getrennte `Invoke-DbaQuery`-Aufrufe.
  `Invoke-DbaQuery` setzt die Sitzung zwischen zwei Aufrufen zurueck: live auf DEV01 gleiche SPID, aber
  `@@TRANCOUNT` im naechsten Aufruf wieder 0, auch mit `-NonPooledConnection`. Jedes Skript war sofort
  festgeschrieben; ein Fehler in Skript 2 liess die Aenderungen von Skript 1 stehen, und `COMMIT` meldete
  "keine entsprechende BEGIN TRANSACTION".
- **Jetzt:** BEGIN, alle Skripte und COMMIT/ROLLBACK laufen ueber eine eigene, nicht gepoolte
  SMO-Verbindung (`ServerConnection`). GO-Trenner funktionieren wie bisher.
- Nach jedem Skript wird `@@TRANCOUNT` geprueft. Ein Skript, das die Wrapper-Transaktion selbst beendet
  (`COMMIT`/`ROLLBACK`) oder eine eigene offen laesst, gilt als fehlgeschlagen; sonst liefen die folgenden
  Skripte ungeschuetzt bzw. das COMMIT schloesse nur die innere Ebene.
- ROLLBACK nur, wenn noch eine Transaktion offen ist (nach `XACT_ABORT` hat SQL Server sie schon beendet).
- Neues Feld `TransactionStatus` im Summary-Objekt und Zeile `Transaction:` im Log: `Committed`,
  `RolledBack`, `EndedByScript`, `Unknown`, `NotWrapped`.
- `OverallStatus` im Summary-Objekt war `SUCCESS`, wenn kein Skript scheiterte, aber das COMMIT; jetzt `FAILED`.
- Fehlermeldungen nennen die SQL-Ursache statt der SMO-Huelle ("An exception occurred while executing...").
- `-NoWrapTransaction` laeuft unveraendert ueber `Invoke-DbaQuery`.

Live auf DEV01 (Windows PowerShell 5.1) geprueft: Erfolg mit GO-Batches (festgeschrieben), Laufzeitfehler
in Skript 2 (auch Skript 1 zurueckgenommen, Skript 3 nicht ausgefuehrt), COMMIT im Skript, offen gelassene
Transaktion, `XACT_ABORT`, Timeout, `-NoWrapTransaction`; danach keine Sitzung mit offener Transaktion.

### Tests

- `tests/Unit/Public/Invoke-sqmDeployScripts.Tests.ps1` (neu, 7 Tests) mit einer nachgebauten
  `ServerConnection`, die `@@TRANCOUNT` wie SQL Server fuehrt. Alle 7 schlagen mit 1.9.187.0 fehl.
  Der Deploy-Test aus `ErrorPathHardening.Tests.ps1` ist darin aufgegangen.
- Quality Gate: Bei `-Pester` steht zu jedem fehlgeschlagenen Test jetzt die Fehlermeldung in der Ausgabe.

**Bekannt, nicht geaendert:** Enthaelt ein Skript `BEGIN TRANSACTION`, fragt die Vorpruefung per `Read-Host`
nach, auch mit `-Confirm:$false`. Unter `-NonInteractive` (z. B. Agent-Job) bricht der Lauf dort ab.

## [1.9.187.0] - 2026-10-21

### Fix: verschluckte Fehler in sechs Funktionen

Leere `catch`-Bloecke haben Fehler verschwiegen, die zu einem falschen Status oder Bericht fuehrten.
Dabei zeigte sich: `Invoke-DbaQuery` wirft mit nur `-ErrorAction Stop` bei einem SQL-Fehler **nicht**,
sondern liefert 0 Zeilen (live geprueft, dbatools 2.9.0). Mehrere Schutzpruefungen erreichten ihren
`catch` deshalb nie, auch wenn er nicht leer war.

- **`Remove-sqmAdOrphanLogin`:** Die Abfragen liefen ohne `-EnableException`. Schlug die sysadmin-Abfrage
  fehl, war die Liste leer statt abzubrechen; schlug die DB-Owner-Pruefung fehl, galt das als "besitzt
  keine Datenbank". Jetzt mit `-EnableException`; eine gescheiterte Owner-Pruefung ueberspringt das Login
  (`Skipped`, "DB-Owner-Pruefung fehlgeschlagen").
- **`Sync-sqmAgNode`:** Ein gescheitertes `Repair-DbaDbOrphanUser` wurde verschluckt und trotzdem
  `Success` gemeldet. Jetzt je Datenbank `Failed` mit Meldung; `Success` nennt "n von m" Datenbanken.
- **`Invoke-sqmSetupReport`:** Schlug die Abfrage der sysadmin-Mitglieder fehl (Abfrage ohne
  `-EnableException`), zeigte die Karte "None" ohne Warnung, also einen sauberen Befund ohne Pruefung.
  Jetzt "(nicht ermittelbar)", rote Karte und "FEHLER: ... BUILTIN-Pruefung nicht durchgefuehrt".
- **`Enable-sqmServiceBroker`:** Scheiterte nach einem Broker-Fehler auch das Zuruecksetzen auf
  `MULTI_USER`, nannte die Fehlermeldung nur den Broker-Fehler. Jetzt steht drin, dass die Datenbank
  noch in `SINGLE_USER` ist, mit dem Befehl zum manuellen Zuruecksetzen.
- **`Invoke-sqmDeployScripts`:** Ein gescheiterter `ROLLBACK` nach gescheitertem `COMMIT` steht jetzt im
  Log statt verschluckt zu werden.
- **`Get-sqmCertificateReport`:** Waren Endpoint- oder TDE-Zuordnung nicht lesbar (z. B. fehlendes
  `VIEW SERVER STATE`), erschienen TDE- und Endpoint-Zertifikate als `UserDefined`. Jetzt Hinweis im
  Ergebnis (`PurposeWarnings`), im Text- und im HTML-Bericht.

### Fix: `Invoke-sqmDeployScripts` brach am Ende jedes Laufs ab

`_Log ''` (Leerzeile im Abschlussblock) rief `Invoke-sqmLogging -Message ''` auf; `-Message` ist
Pflicht und lehnt leere Zeichenfolgen ab. Jeder Lauf endete deshalb nach dem Deployment mit
"Das Argument kann nicht an den Parameter 'Message' gebunden werden" (seit Einfuehrung der Funktion).
Leerzeilen gehen jetzt nur noch in die Logdatei.

**Bekannt, nicht behoben:** Der Transaktions-Wrapper schuetzt nicht. `BEGIN TRANSACTION`, die Skripte und
`COMMIT` laufen in verschiedenen Sitzungen; auf DEV01 meldet `COMMIT` "keine entsprechende BEGIN
TRANSACTION", die Skripte sind bereits festgeschrieben, das Ergebnis lautet `FAILED`.

### Tests

- `tests/Unit/Public/ErrorPathHardening.Tests.ps1` (neu) sowie Erweiterungen in `Sync-sqmAgNode.Tests.ps1`
  und `OrphanLoginAndExcludePermission.Tests.ps1`: 10 Tests, die den frueher verschluckten Fehler ausloesen
  und die Meldung pruefen. Alle 10 schlagen mit dem alten Code fehl. Die `Invoke-DbaQuery`-Mocks werfen
  nur mit `-EnableException`, wie das echte dbatools.
- Quality Gate: `BareShouldThrow` zaehlt `Should -Throw '*Text*'` (Meldung positional) nicht mehr.

## [1.9.186.0] - 2026-10-18

### Fix: `Get-sqmConnectionStats` zaehlte MARS-Sitzungen mehrfach

- Die Abfrage verband `sys.dm_exec_sessions` per `LEFT JOIN` mit `sys.dm_exec_requests` und
  `sys.dm_exec_connections`. Bei Verbindungen mit `MultipleActiveResultSets=True` (MARS) hat eine Sitzung mehrere
  Requests und mehrere logische Verbindungen; jede Kombination wurde als eigene Zeile gezaehlt. Live gegen SQL
  Server 2022 nachgestellt: eine MARS-Sitzung mit zwei offenen Readern erschien viermal (`ConnectionCount = 4`
  statt 1), `TotalConnections` war entsprechend zu hoch, ebenso Verbindungsauslastung und Gruppenzaehler.
- Request und Verbindung werden jetzt per `OUTER APPLY (SELECT TOP (1) ...)` geholt (Request mit der laengsten
  Laufzeit, Verbindung bevorzugt die Elternverbindung): eine Zeile je Sitzung. Nach dem Fix liefert dieselbe
  MARS-Sitzung `ConnectionCount = 1`.

### Tests

- `ReportFunctions.Tests.ps1`: Test auf die Abfrageform (kein `LEFT JOIN` auf Requests/Verbindungen).

## [1.9.185.0] - 2026-10-18

### Fix: `Get-sqmAutoGrowthReport` pruefte die Logdateien nicht und typisierte Dateien falsch

- **Logdateien fehlten im Bericht.** Die Funktion lief nur ueber `$db.FileGroups`; Logdateien liegen in
  `$db.LogFiles`. Dadurch konnte die Warnung "Log-Datei unbegrenzt" nie ausgeloest werden.
- **Alle Dateien hatten `FileType = Log`.** SMO-Dateien (`DataFile`/`LogFile`) haben keine Eigenschaft `Type`;
  der Vergleich `$file.Type -eq 'Rows'` war immer falsch. Der Dateityp ergibt sich jetzt aus der Herkunft
  (Dateigruppe = `Data`, `LogFiles` = `Log`).
- **`GrowthType = None` (feste Dateigroesse) wurde als Prozent-Wachstum gemeldet** ("Prozent-Wachstum (besser in MB)",
  Warning). Jetzt `GrowthType = None`, Status `Info`, Hinweis "Autogrowth deaktiviert (feste Dateigroesse)".
  Fuer solche Dateien entfaellt auch die Pruefung auf unbegrenzte Logdateien.

### Tests

- Neue Verhaltenstests fuer fuenf Berichtsfunktionen: `Get-sqmAutoGrowthReport`, `Get-sqmAgentJobHistory`,
  `Get-sqmLongRunningQueries`, `Get-sqmConnectionStats` und `Get-sqmErrorLog` (Bewertung, Filter, gebaute Abfragen,
  Berichtsdateien, Fehlerpfade). Die Tests zu `Get-sqmAutoGrowthReport` schlagen gegen 1.9.184.0 fehl.

## [1.9.184.0] - 2026-10-18

### Fix: doppelte Ergebnisse bei vorzeitigem Ende

- **Acht Funktionen gaben bei einem vorzeitigen `return $results` im process-Block jedes Ergebnis doppelt aus**,
  weil der end-Block dieselbe Liste noch einmal zurueckgibt. Aufgefallen bei `Import-sqmDatabaseLogins` (Datei
  ohne Login-Bloecke); dasselbe Muster steckte in `Copy-sqmLogins` (7 Stellen, u.a. Verbindungsfehler zur
  Quelle), `Import-sqmDatabaseSettings`, `Import-sqmServerConfiguration`, `Invoke-sqmSetDatabaseRecoveryMode`,
  `Invoke-sqmSqlAlwaysOnAutoseeding`, `Invoke-sqmUserDatabaseBackup` (keine Datenbanken gefunden) und
  `Repair-sqmAlwaysOnDatabases`. Im process-Block steht jetzt ein blosses `return`; die Liste kommt einmal
  aus dem end-Block.

### Tests

- Neue Verhaltenstests fuer 9 weitere Funktionen: `Invoke-sqmTempSysadminAction`, `Grant-sqmTemporarySysadmin`,
  `Restore-sqmSysadminAccess` (Dienst wird nach der Notfallprozedur immer wieder normal gestartet, kein
  Notfall-Zugriff bei vorhandenem sysadmin, Trigger/Policy werden wiederhergestellt),
  `Export-`/`Import-`/`Sync-sqmDatabaseLogins` (sysadmin und sa landen nie in der Datei, Escaping, Statuswerte aus
  den PRINT-Meldungen, Rundlauf Export -> Import).
- Neuer Vertragstest `tests/Unit/OutputContract.Tests.ps1`: kein `return X` im process-Block, wenn der
  end-Block ebenfalls `return X` ausgibt (203 Faelle, eine pro Funktionsdatei).

## [1.9.183.0] - 2026-10-17

### Fix: Fehler, die beim Nachziehen der Testabdeckung aufgefallen sind

- **`Remove-sqmAdOrphanLogin`** entfernte in der Praxis nichts: `@((Invoke-DbaQuery ...).name)` ergibt bei
  null Zeilen ein Array mit einem `$null`-Element (Count 1). Dadurch galt jedes verwaiste Login als
  "Besitzt Datenbank(en):" und wurde uebersprungen. Bei den Serverrollen stand im Rollback-Skript
  zusaetzlich eine ungueltige Zeile `ALTER SERVER ROLE [] ...`. Die Abfragen filtern jetzt ueber
  `ForEach-Object`, ein leeres Ergebnis ist ein leeres Array.
- **`Remove-sqmAdOrphanLogin`** loescht nicht mehr, wenn das Rollback-Skript nicht geschrieben werden konnte
  (bisher nur eine Warnung im Log, danach wurde trotzdem `DROP LOGIN` ausgefuehrt). Das Login erscheint als
  `Skipped`; wer ohne Skript loeschen will, nutzt weiterhin `-SkipBackup`.
- **`Repair-sqmDbOwnerRisk`, `Set-sqmDatabaseOwner`, `Remove-sqmMasterDbCustomObjects`**: Bezeichner mit `]`
  wurden mit `-replace '\]', '\]\]'` escaped. Als Ersetzungstext liefert das woertlich `\]\]`, das SQL war
  dadurch fuer jeden Namen mit `]` ungueltig. Jetzt `]]`.
- **`Find-sqmDatabaseObject`**: mit `-SearchDefinition` galt `-ObjectType` nur fuer den Definitionstreffer
  (`A OR B AND C`); die Namensbedingung ist jetzt geklammert. Hochkommas in `-ObjectType` werden verdoppelt.
- **`Get-sqmLinkedServerUsage`**: Hochkommas im Namen des Linked Servers werden verdoppelt (vorher
  Syntaxfehler, den die Funktion still verschluckte).

### Tests

- Neue Verhaltenstests fuer 19 bisher ungetestete Funktionen: `Test-sqmMaxDop`, `Test-sqmMaxMemory`,
  `Test-sqmCostThreshold`, `Test-sqmTempDbFileCount`, `New-sqmRandomSaPassword`, `Get-sqmSupportedCollations`,
  `Get-sqmDbOwnerRisk`, `Repair-sqmDbOwnerRisk`, `Set-sqmDatabaseOwner`, `Remove-sqmMasterDbCustomObjects`,
  `Test-sqmOlaInstallation`, `Find-sqmDatabaseObject`, `Get-sqmLinkedServerUsage`, `Test-sqmBackupIntegrity`,
  `Remove-sqmDatabaseFromAG`, `Remove-sqmAdOrphanLogin`, `Set-sqmBackupExcludePermission` sowie
  `Set-sqmTcpPort` und die Treiber-Funktionen (`-WhatIf`).
- Neuer Vertragstest `tests/Unit/Help.Contract.Tests.ps1` fuer alle 204 exportierten Funktionen: Synopsis
  vorhanden, Credential-Parameter sind `PSCredential`, Passwort-Parameter nie `String`; bekannte Hilfe-Luecken
  (Description/Beispiel) sind festgehalten, neue Luecken schlagen fehl.

## [1.9.182.0] - 2026-10-17

### Fix: `-WhatIf` / `-Confirm` fuer zustandsaendernde Funktionen

- **`Set-sqmTcpPort`** schrieb den TCP-Port ohne Rueckfrage in die Registry. Jetzt `SupportsShouldProcess`;
  mit `-WhatIf` kommt `Status = 'WhatIf'`, die Registry bleibt unveraendert.
- **`Install-/Uninstall-sqmDb2Driver`, `-sqmOdbcDriver`, `-sqmJdbcDriver`**: gleiches Verhalten. Installer,
  `msiexec /x`, Kopieren bzw. Loeschen der JAR-Dateien und das Bereinigen der CLASSPATH-Variable
  laufen nur noch, wenn `ShouldProcess` zustimmt; mit `-WhatIf` ist `Status = 'WhatIf'`.
  Die Standard-Bestaetigung bleibt aus (ConfirmImpact Medium), bestehende Aufrufe laufen unveraendert.
- **Variablennamen**: Schleifenvariable `$profile` (Export-sqmServerConfiguration, Invoke-sqmConfigRollback),
  `$matches` (Test-sqmLoginGroupAccess) und der Skriptblock-Parameter `$args` (Test-sqmTsmConnection)
  verdeckten automatische Variablen von PowerShell und heissen jetzt `$mailProfile`, `$matchedAccounts`
  und `$cmdLine`.
- Neuer Vertragstest `tests/Unit/ShouldProcess.Contract.Tests.ps1`: jede Public-Funktion mit Verb
  Set/Remove/New/Install/... muss `SupportsShouldProcess` deklarieren (Ausnahmen: `New-sqmRandomSaPassword`,
  `New-sqmSetupReport`), dazu Verhaltenstests fuer `-WhatIf`.

## [1.9.181.0] - 2026-10-17

### Neu: Standort-Profil statt fest eingebauter Umgebungswerte

- Umgebungsspezifische Vorgaben (Agent-Job-Namen, Freigabepfade fuer die dbatools-Baseline, Update-Quelle,
  SSRS-Installer, Monitoring-Account, Policy-Name, Monitoring-Registry-Pfad) und die Regeln, wann sie gelten
  (Modulpfad, Domaene), stehen nicht mehr im Modulcode, sondern in einem optionalen, nicht versionierten
  Standort-Profil `sqmSQLTool.site.json`. Gesucht wird im Modulordner und unter
  `%ProgramData%\MSSQLTools\`. Aufbau und Abschnitte: `Docs/SiteProfile.md`.
- Verhalten mit Profil unveraendert: gleiche Werte, gleicher Vorrang vor `config.json`, gleiche Freigabepfade
  in gleicher Reihenfolge (neuer Pfad vor Legacy-Pfad) beim dbatools-Fallback des Modulimports und beim
  Sideloading in `Install.ps1`. Geprueft per Vergleich alte/neue Version auf einem simulierten Laufwerk unter
  PowerShell 7 und Windows PowerShell 5.1.
- `Install.ps1` legt ein Profil aus der Installationsquelle zusaetzlich unter `%ProgramData%\MSSQLTools\` ab,
  damit es Modul-Updates aus Quellen ohne Profil ueberlebt und fuer alle Benutzer gilt.
- **Wichtig fuer bestehende Installationen mit Standortwerten:** vor dem Verteilen dieser Version das
  Standort-Profil neben `Install.ps1` in die Installationsquelle legen. Ohne Profil gelten die neutralen
  Standardwerte; steht `CheckProfile` dann noch auf `Site`, warnt der Modulimport.
- Neue Konfigurationsschluessel: `OlaJobNameBackupExcludeSync` (Sync-Job von
  `New-sqmOlaUsrDbBackupJob -UseExcludeTable`, Standard `sqm BackupExclude - SYNC`; bisher aus dem Praefix des
  FULL-Job-Namens abgeleitet) und `MonitoringRegistrySubKey` (`Invoke-sqmMonitoringKey`, Standard
  `sqmSQLTool\SystemCenter` unter `HKLM:\<RegistryBase>`; bisher fest im Code).
- `CheckProfile`: neuer Wert `Site`. Der fruehere Wert wird bei `Set-sqmConfig -CheckProfile` und aus
  `config.json` weiter akzeptiert und als `Site` gefuehrt.
- `Export-sqmAlwaysOnConfiguration`: Warnungen und Berichte sprechen beim ReadableSecondary-Check vom
  Betriebsstandard statt von einem Kundennamen.
- Hilfetexte, Beispiele, Kommentare und Tests ohne Kundenbezug; zwei kundeninterne Anleitungen aus `Docs/`
  entfernt. Neue Tests `tests/Unit/Config/SiteProfile.Tests.ps1` (Profil an/aus, Detection, Defaults,
  dbatools-Fallback-Reihenfolge, Alias, Code frei von Kundenkennungen).

## [1.9.180.0] - 2026-10-17

### Entwicklung: Pruefung auf doppelte Parameterbindung erweitert

- `Tools/Test-DuplicateParameterBinding.ps1` (laeuft im pre-push-Hook und in der CI) prueft jetzt **jeden Schluessel**
  einer Splat-Hashtable, nicht nur Common Parameter. Anlass: sqmSQLTool 1.9.178.0 hatte
  `$connParams = @{ SqlInstance; SqlCredential; Database }` plus `Invoke-DbaQuery @connParams -Database 'master'`
  - unter Windows PowerShell 5.1 `ParameterAlreadyBound`, unter PowerShell 7 gewinnt stillschweigend der
  explizite Wert. Pre-push-Pruefung und alle pwsh-Tests waren gruen.
- Die Schluessel werden pro Funktion in Textreihenfolge bis zum Aufruf verfolgt: Hashtable-Literale (auch
  `[ordered]`), `$p['X'] =`, `$p.X =`, `.Add()`, `+= @{}`, Kopien per `.Clone()` oder Zuweisung. `.Remove()`
  vor dem Aufruf, eine unbedingte Neuzuweisung und `.Clear()` verhindern Fehlalarme; Zuweisungen im if-Zweig
  gelten nicht fuer den else-Zweig.
- Abkuerzungen: Common Parameter ueber Alias (`-ea`, das bisher trotz Kommentar nicht erkannt wurde) und
  eindeutigen Praefix; Funktionen aus dem Repository ueber ihren `param()`-Block inkl. `[Alias()]`. Bei fremden
  Befehlen (dbatools) nur exakter Vergleich, damit `-Query` neben `QueryTimeout` kein Treffer ist.
- Neuer Schalter `-PassThru` (Treffer als Objekte). 13 Pester-Tests in
  `tests/Test-DuplicateParameterBinding.Tests.ps1`, darunter ein Lauf unter `powershell.exe` 5.1, der den
  Abbruch beim alten Muster und die Korrektur per `.Clone()` bestaetigt.
- Erster Lauf ueber das Repository: 6 Treffer in `tests/Unit/Public/Invoke-sqmSsrsMigration.Tests.ps1`
  (`@script:Base` mit `SourceFolder`/`DestinationReportServer` plus derselbe Parameter explizit) - diese Tests
  liefen nur, weil Pester 5 unter pwsh laeuft. Jetzt per `$script:Base.Clone()` mit ueberschriebenem Schluessel;
  55/55 Tests gruen. Im Modulcode selbst keine weiteren Treffer.

## [1.9.179.0] - 2026-10-17

### Fehlerbehebungen: Zertifikatsfunktionen

- **Windows PowerShell 5.1: `Install-sqmCertificate`, `New-sqmSqlCertificate` und `New-sqmCertificateRequest`
  brachen ab** mit "Parameter Database mehrfach angegeben": `@connParams` enthielt bereits `-Database`, die
  Abfragen in master gaben es ein zweites Mal an (PowerShell 7 ignoriert das stillschweigend). Betroffen waren
  Endpoint- und TDE-Bindung in `Install-sqmCertificate`, die gesamte Erneuerung in `New-sqmSqlCertificate` und
  die Vorlage per `-CertificateName` in `New-sqmCertificateRequest`.
- **`Install-sqmCertificate -SetSqlServerSslCert` hat nie gebunden**: der Registry-Pfad wurde aus einer nie
  gesetzten Variable gebaut. Die TLS-Bindung laeuft jetzt ueber `Set-sqmSqlTlsCertificate` (Registry-Schluessel
  aus `Instance Names\SQL`, Leserecht auf den Private Key fuer das Dienstkonto). `-Purpose SSL` importiert das
  Zertifikat nur noch in `LocalMachine\My`, nicht mehr zusaetzlich nach `sys.certificates`.
- **PFX-Import in SQL Server**: das erzeugte `CREATE CERTIFICATE` hatte kein `WITH FORMAT = 'PFX'` und konnte
  daher nicht funktionieren. Jetzt korrekt fuer SQL Server 2022+; aeltere Versionen bekommen eine klare Meldung
  (CER + PVK verwenden) statt eines fehlgeschlagenen Imports.
- **`-Purpose AlwaysOn` mit reinem Public Key** stellte den lokalen Endpoint auf das Zertifikat des Partners um
  (scheitert, ein Endpoint braucht den Private Key). Jetzt: ohne Private Key keine Endpoint-Aenderung; neuer
  Parameter `-AuthorizationUser` setzt den Besitzer (`CREATE CERTIFICATE ... AUTHORIZATION`), also den Benutzer
  des Endpoint-Logins, damit der Partner akzeptiert wird. Ohne den Parameter erscheint eine Warnung mit dem
  noetigen `ALTER AUTHORIZATION`.
- **Service Broker**: Endpoint-Suche und `ALTER ENDPOINT` verwenden jetzt `sys.service_broker_endpoints` und
  `FOR SERVICE_BROKER` statt immer `DATABASE_MIRRORING` (`Install-sqmCertificate` und `New-sqmSqlCertificate`).
- `Install-sqmCertificate` prueft vorab, ob ein Database Master Key existiert (Private-Key-Import) und ob der
  `-AuthorizationUser` existiert; Pfade und Passwoerter werden fuer T-SQL korrekt maskiert.
- **`New-sqmSqlCertificate`**: die Hilfe versprach ein Umbenennen des alten Zertifikats (`_OLD_<Datum>`), das es
  nie gab und das SQL Server auch nicht kann. Hilfe korrigiert, `-RenameOldCertificate` ist wirkungslos und bleibt
  nur aus Kompatibilitaet. Neu: das **neue** Zertifikat wird sofort mitgesichert (.cer + .pvk), das Verzeichnis
  wird per `xp_create_subdir` auf dem SQL Server angelegt (vorher scheiterte `BACKUP CERTIFICATE` bei
  Remote-Instanzen). Das Protokoll nennt nicht mehr den nicht existierenden Schalter `-ForAlwaysOn`, sondern die
  richtige Reihenfolge: neuen Public Key auf allen Partnern importieren, erst dann den Endpoint umstellen.
- `New-sqmCertificateRequest` ohne `-Subject` scheiterte bei benannten Instanzen (`HOST\INSTANZ` als DNS-Name).

### Neu: `Set-sqmConfig -TrustServerCertificate`

- Den Schalter erwaehnte das Modul schon, es gab ihn aber nicht. `$false` laesst alle dbatools-Verbindungen des
  Moduls das Serverzertifikat pruefen (vertrauenswuerdige CA, passender Name, nicht abgelaufen), `$true`
  (Standard) vertraut jedem Zertifikat. Sofort wirksam, in `config.json` gespeichert und beim naechsten Import in
  beide Richtungen angewendet.

## [1.9.178.0] - 2026-10-17

### Neue Funktion: `Invoke-sqmIndexOptimize` - Indexwartung mit sinnvollen Vorgaben

- Fragmentierung < 5 %: nichts, 5 bis < 30 %: `REORGANIZE`, ab 30 %: `REBUILD`. Nur Indizes ab 1000 Seiten
  (~8 MB); die Fragmentierung wird per `sys.dm_db_index_physical_stats` (LIMITED) nur fuer diese gelesen
  (Vorfilter ueber `sys.dm_db_partition_stats`), kleine Indizes kosten nichts.
- `-Online Auto`: ONLINE auf Enterprise/Developer/Evaluation/Azure, mit `WAIT_AT_LOW_PRIORITY (MAX_DURATION = 1
  MINUTES, ABORT_AFTER_WAIT = SELF)` - ein Rebuild blockiert die Anwendung nie, bekommt er die Sperre nicht,
  wird der Index als `Failed` gemeldet und der Lauf geht weiter. Ohne ONLINE (Standard, XML-/Spatial-Index)
  offline nur mit `-AllowOfflineRebuild $true` (Standard), sonst `REORGANIZE`. `ALLOW_PAGE_LOCKS = OFF` -> Rebuild.
- Partitionierte Indizes je Partition, Columnstore `REORGANIZE` ab 20 % geloeschter Zeilen. Heaps, deaktivierte
  (ein Rebuild wuerde sie aktivieren), hypothetische und Memory-Optimized-Indizes, READ_ONLY-Datenbanken und
  AG-Secondaries bleiben unberuehrt.
- `-TimeLimitMinutes` (Wartungsfenster, Rest `NotStarted`), `-UpdateStatistics` (anschliessend
  `Invoke-sqmUpdateStatistics`), `-MaxDop`, `-SortInTempdb`, `-FillFactor`, `-WhatIf` zeigt das Kommando.

### Erweiterung: `Invoke-sqmUpdateStatistics` mit adaptiven Vorgaben

- Bisher: jede geaenderte Statistik `WITH FULLSCAN`. Jetzt nur, wo es sich lohnt:
  `modification_counter >= MIN(SQRT(1000 * Zeilen), Zeilen * 10 %)` (`-ModificationThreshold Dynamic`,
  `-ModificationPercent`), dazu geaenderte Statistiken aelter als 30 Tage (`-MaxAgeDays`).
- Stichprobe: `FULLSCAN` bis 1 Mio. Zeilen (`-FullScanRowLimit`), darueber etwa so viele Zeilen, mindestens 1 %
  (10 Mio.: 10 %, 100 Mio.: 1 %). Eine persistierte Stichprobe (`PERSIST_SAMPLE_PERCENT`) wird beibehalten.
- `NORECOMPUTE` bleibt erhalten (ein schlichtes `UPDATE STATISTICS` haette es entfernt). READ_ONLY-Datenbanken,
  AG-Secondaries und temporaere Statistiken lesbarer Secondaries werden uebersprungen.
- Neue Ergebnisspalten `Rows`, `Modifications`, `LastUpdated`, `Option`, `Reason`, `Duration_s`; Status
  `WhatIf`/`NotStarted` (`-TimeLimitMinutes`). Laengere Updates brechen nicht mehr nach dem dbatools-Timeout ab.
- Altes Verhalten: `-SamplePercent 0 -ModificationThreshold Any`.

### Erweiterung: `Invoke-sqmLogShrink` meldet, warum aktive VLFs vorliegen und warum es so viele sind

- Vor und nach dem Shrink je Datenbank eine Analyse (nur Metadaten): `log_reuse_wait_desc` mit Ursache und
  Empfehlung - `LOG_BACKUP` (letztes Log-Backup), `ACTIVE_TRANSACTION` (Session, Login, Host, Programm, seit wann),
  `AVAILABILITY_REPLICA` (nachhinkendes/angehaltenes Replikat mit Queues), `REPLICATION` (Log Reader/CDC),
  `CHECKPOINT`/`OLDEST_PAGE` u. a. Die aelteste offene Transaktion wird immer genannt, auch wenn SQL Server
  einen anderen Wartegrund zeigt (direkt nach einem Log-Backup meist `OLDEST_PAGE`).
- Liegt der letzte aktive VLF am Dateiende, wird nicht geshrinkt (Status `Blocked`) und der Grund gemeldet,
  auch bei `NOTHING`. Wird das Ziel nicht erreicht, nennt die Meldung die konkrete Ursache statt
  "aktive VLFs verhindern weitere Verkleinerung".
- VLF-Anzahl (ab 300 Warning, ab 1000 Critical) mit Ursache (prozentuales Wachstum, kleiner fester Zuwachs,
  viele VLFs unter 1 MB) und Empfehlung (Zielgroesse, Autogrowth). Neue Spalten `LogReuseWait`, `Cause`,
  `Recommendation`, `MinReachable_MB`, `VlfCount`, `VlfCountAfter`, `VlfStatus`, `VlfCause`, ...
- Neuer Schalter `-AnalyzeOnly` (nur Analyse, Status `Analyzed`).

## [1.9.177.0] - 2026-10-15

### Fix: `Get-sqmSpnReport` liefert auch dann ein Ergebnis, wenn `setspn -L` scheitert

- Scheiterte `setspn -L` (kein DC erreichbar, Konto nicht gefunden) oder fehlte `setspn.exe`, endete die
  Instanz mit einem Fehler und ohne Bericht; ohne `-ContinueOnError` brach der ganze Aufruf ab. Unter
  PowerShell 5.1 mit `ErrorActionPreference = 'Stop'` (z. B. aus der GUI) wurde schon die stderr-Ausgabe
  von setspn zur Ausnahme.
- Jetzt: WARNING im Log, die erwarteten SPNs werden mit Status `Unchecked` samt `setspn -S`-Kommando
  ausgeliefert, Instanzstatus `Warning`, Meldung nennt die setspn-Fehlermeldung. TXT/CSV/HTML enthalten
  einen eigenen Abschnitt "Nicht geprueft". Neue Ergebnisspalte `CountUnchecked`.
- Fix: bei genau einer fehlenden oder unerwarteten SPN meldete die Instanz `OK` ("Alle SPNs korrekt
  gesetzt"), weil `.Count` auf einem Einzelobjekt unter 5.1 leer ist. Zaehler jetzt per `@()`.
- Ohne DNS-Suffix (FQDN = Hostname) wurden alle erwarteten SPNs doppelt gelistet; jetzt dedupliziert.

## [1.9.176.0] - 2026-10-15

### Erweiterung: `Get-sqmAgentJobHistory` schreibt jetzt einen HTML-Report

- Neben der CSV-Datei entsteht eine gleichnamige `.html`-Datei (Zusammenfassung je Job mit Laeufen,
  Fehlschlaegen, letztem Lauf und Ergebnis, darunter der komplette Verlauf; Failed rot, Retry/Canceled gelb).
  Der Report wird geoeffnet, `-NoOpen` unterdrueckt das.
- `-OutputPath` bleibt der Pfad der CSV-Datei; wird eine `.html`-Datei angegeben, entsteht die CSV daneben.
- Ohne passende Jobs wird ein leerer Report geschrieben statt gar keiner.
- Fix: ein Verbindungsfehler kam bisher nur als dbatools-Warnung an, die Funktion lieferte still 0 Zeilen
  und eine leere CSV. `Get-DbaAgentJob`/`Get-DbaAgentJobHistory` laufen jetzt mit `-EnableException`,
  der Fehler wird geloggt bzw. mit `-EnableException` geworfen.

## [1.9.175.0] - 2026-10-14

### Erweiterung: `Grant-sqmVolumeAccess -Inheritance On|Off`

- `On` (Standard, wie bisher): vererbbare ACE `(OI)(CI)`, erreicht alle Unterordner und Dateien; Ordner mit
  unterbrochener Vererbung werden gesucht und explizit berechtigt.
- `Off`: ACE ohne Vererbungsflags, gilt nur fuer den Zielordner selbst. Unterhalb wird nichts geaendert und
  nichts durchsucht (`-IncludeFiles` wird mit Warnung ignoriert). Beispiel: eine Gruppe darf die Wurzel von
  `H:\` oeffnen, bekommt aber nichts auf die Ordner darin.
- Eine vorhandene nicht vererbbare ACE zaehlt bei `On` nicht als vorhanden (es wird nachgezogen); eine
  vorhandene vererbbare ACE deckt `Off` ab (`AlreadyPresent`). Inherit-only-ACEs zaehlen nie, sie gelten
  nicht fuer den Ordner selbst.
- Neue Ergebnisspalte `Inheritance`.
## [1.9.174.0] - 2026-10-14

### Neu: `Grant-sqmVolumeAccess` - Gruppe/Konto auf Datenvolumes berechtigen, auch bei unterbrochener Vererbung

Setzt fuer die gewaehlten Principals eine vererbbare Allow-ACE `(OI)(CI)` auf die Wurzel jedes Ziels
(Standard F:, G:, H:, I:) und zusaetzlich explizit auf jeden Ordner, dessen Vererbung abgeschaltet ist.
Von dort erreicht sie alles darunter.

| Parameter | Bedeutung |
|---|---|
| `-Principal` | `AuthenticatedUsers` (S-1-5-11), `Administrators` (S-1-5-32-544), auch beide; ueber die SID, unabhaengig von der Sprache |
| `-Account` | weitere Gruppen/Konten (`DOMAIN\SQL-Readers`) oder SIDs |
| `-Rights` | `ReadAndExecute` (Standard), `Read`, `Modify`, `FullControl` |
| `-DriveLetter` / `-Path` | ganze Laufwerke oder einzelne Ordner |
| `-ExcludeDrive` | Standard C, S; das Systemlaufwerk ist immer ausgeschlossen |
| `-IncludeFiles` | auch Dateien mit unterbrochener Vererbung (liest die ACL jeder Datei) |

Gegenueber `icacls <Wurzel> /grant ... /T`:

- keine doppelte ACE (explizit + geerbt) auf jedem Ordner und keine erneute Weitergabe des ganzen
  Teilbaums je Ordner (auf grossen Volumes Stunden);
- `System Volume Information` und `$RECYCLE.BIN` werden uebersprungen (dort ist auch Administratoren
  der Zugriff verweigert, jeder Lauf endete mit Fehler);
- Junctions, Symlinks und Mountpoints werden nicht betreten, ein fremdes Volume wird nie geaendert;
- vorhandene Rechte werden erkannt (`AlreadyPresent`), ein zweiter Lauf aendert nichts;
- **nach jeder Aenderung wird die ACL nachgelesen.** `icacls /C` liefert auch bei "Zugriff verweigert"
  Exitcode 0, und die Summenzeile ("... 0 Dateien ist ein Verarbeitungsfehler aufgetreten" /
  "Failed processing 0 files") ist kein Fehler. Weder Exitcode noch Textsuche sind verlaesslich.

Rueckgabe je Ziel und Principal: `Path`, `Scope` (Root/ProtectedFolder/ProtectedFile), `Principal`, `Sid`,
`Rights`, `Action` (Granted/AlreadyPresent/WhatIf/Failed/Skipped), `Message`. Nur lokal, erhoehte Sitzung.
Es werden nur Rechte hinzugefuegt, nie entfernt.

**Sicherheitshinweis:** "Authenticated Users" mit Lesen auf Daten-, Log- und Backup-Volumes heisst, dass
jeder angemeldete Benutzer jede `.bak`-Datei lesen kann. Wo moeglich eine eigene Gruppe (`-Account`) und
einen engen `-Path` verwenden.
## [1.9.173.0] - 2026-10-13

### Neu: `Get-sqmBackupExcludeReport` - Bericht der Ausschlusstabelle

Liest `master.dbo.sqm_BackupExclude` (und `sqm_BackupExclude_History`) und verbindet sie mit
`sys.databases` und der msdb-Historie. Nur lesend, Bericht als TXT, CSV (`;`) und HTML.

| Status | Bedeutung |
|---|---|
| Excluded | `IsActive = 0 AND IsOrphaned = 0` - wird von den Jobs mit `-UseExcludeTable` uebersprungen |
| Active | `IsActive = 1` - wird gesichert |
| Orphaned | Datenbank existiert nicht mehr, Zeile bleibt |
| NotInTable | Datenbank existiert, aber noch keine Zeile - wird gesichert, naechster Sync oder DDL-Trigger traegt sie ein |

- **"Ausgeschlossen von / am" kommt aus der History** (letzte Aenderung `IsActive` -> 0). `ExcludedBy`/
  `ExcludedAt` der Haupttabelle halten nur den INSERT fest (Sync-Job, DDL-Trigger), nicht den Ausschluss
  ueber die GUI. Ohne History-Tabelle sagt der Bericht das, statt ein falsches Datum zu zeigen.
- Hinweise je ausgeschlossener Datenbank: kein Grund eingetragen; Recovery FULL/BULK_LOGGED (ohne Log-Backups
  waechst das Log bis die Platte voll ist); trotz Ausschluss ein Full nach dem Ausschluss vorhanden.
- `-Status` filtert die Zeilen (die Zaehler bleiben vollstaendig), `-IncludeHistory` haengt das
  Aenderungsprotokoll der letzten `-HistoryDays` (Standard 90) Tage an.
- Fehlt die Tabelle: Status `NoTable` - es gibt keine Ausschluesse, alle Datenbanken werden gesichert.

### Fehler: `Test-sqmBackupStatus` - "von ... seit ..." beim Ausschluss

Zeigte `ExcludedBy`/`ExcludedAt` der Haupttabelle, also wann die Zeile eingefuegt wurde (meist vom Sync-Job),
nicht wann und von wem ausgeschlossen wurde. Liest das jetzt aus `sqm_BackupExclude_History`; ohne
History steht "Zeitpunkt unbekannt".
## [1.9.172.0] - 2026-10-13

### Neu: `Test-sqmBackupStatus` - Backup-Kontrolle mit Ausschlusstabelle

Ein Status je Datenbank, gemessen an Grenzwerten: neuestes Full oder Diff (`-MaxFullAgeHours`, Standard 26),
neuestes Full allein (`-MaxFullOnlyAgeDays`, Standard 8), neuestes Log bei FULL/BULK_LOGGED
(`-MaxLogAgeMinutes`, Standard 60, 0 = aus). Bericht als TXT, CSV (`;`) und HTML.

| Status | Bedeutung |
|---|---|
| OK | alle Sicherungen innerhalb der Grenzen |
| Warning | Log ueberfaellig, oder noch kein Full, aber juenger als `-MaxFullAgeHours` |
| Critical | Full/Diff zu alt, oder kein Full und aelter als `-MaxFullAgeHours` |
| Excluded | in `master.dbo.sqm_BackupExclude` mit `IsActive = 0 AND IsOrphaned = 0` (gleiche Bedingung wie die Backup-Jobs), mit Grund, von wem, seit wann |
| Skipped | offline/restoring, oder AG-Primary nicht erreichbar |

- **Nach dem letzten Backup-Lauf angelegte Datenbanken** werden vermerkt (`NewSinceLastBackup`, im
  Berichtskopf aufgelistet). Letzter Lauf = neuestes regulaeres Full irgendeiner nicht ausgeschlossenen
  Benutzerdatenbank; `-ExcludeDatabase` verschiebt ihn nicht.
- Es zaehlen nur Sicherungen ab `create_date`: eine neu angelegte oder per Restore ersetzte Datenbank erbt
  nicht die Historie ihrer gleichnamigen Vorgaengerin (wird als Hinweis gemeldet). COPY_ONLY-Fulls zaehlen nicht.
- AG-Datenbanken auf einem Secondary werden gegen die msdb des aktuellen Primary geprueft, denn die Jobs
  sichern sie seit 1.9.166.0 nur dort.
- Alle Alter werden gegen die Serveruhr (`GETDATE()`) gerechnet, nicht gegen die des Clients.
- `-IgnoreExcludeTable` bewertet ausgeschlossene Datenbanken wie alle anderen.
- `msdb.dbo.backupset` wird je Instanz nur einmal gelesen (ein `GROUP BY`).

### Erweiterung: `Invoke-sqmHealthReport` - Abschnitt `Backups`

Neuer Abschnitt mit `Test-sqmBackupStatus`: Befunde fuer Warning/Critical, ausgeschlossene Datenbanken
erzeugen keinen Befund, nach dem letzten Lauf angelegte Datenbanken einen Info-Befund.
## [1.9.171.0] - 2026-10-13

### Fehler: Backup-Pfad `Usr-db\Usr-db` bei automatisch ermitteltem Verzeichnis

`Invoke-sqmUserDatabaseBackup` verlangt, dass die Server-Eigenschaft `BackupDirectory` auf `\Usr-db`
endet. Die Job-Funktionen haengen bei automatisch ermitteltem Pfad aber immer `\Usr-db` (bzw. `\Sys-db`)
an. Auf so konfigurierten Servern entstand `...\Usr-db\Usr-db` bzw. `...\Usr-db\Sys-db`.

- `New-sqmOlaUsrDbBackupJob`, `New-sqmBackupMaintenanceJob`: `\Usr-db` wird nur noch angehaengt, wenn das
  Verzeichnis nicht schon darauf endet (Gross-/Kleinschreibung egal, abschliessender `\` wird entfernt).
- `New-sqmOlaSysDbBackupJob`: ein abschliessendes `\Usr-db` wird vor dem Anhaengen von `\Sys-db` entfernt.
- `-UseExcludeTable`: der aus dem bestehenden Job gelesene Pfad wird auch mit abschliessendem `\` korrekt
  von `\Usr-db` befreit.
- Explizit uebergebene Pfade (`-BackupDirectory`, `-BackupPath`) werden wie bisher unveraendert verwendet.
## [1.9.170.0] - 2026-10-12

### Neu: `Invoke-sqmHealthReport` - alle Pruefungen, ein Bericht

Ein Aufruf, ein Ordner `HealthReport_<Instanz>_<Zeit>`: `index.html` mit einer nach Schwere sortierten
Befundliste (Critical, Warning, Info) und einer kompakten Tabelle je Abschnitt, darunter `Details\` mit
allen Einzelberichten (verlinkt), `Findings.csv`, auf Wunsch `.sqlplan`-Dateien und ein ZIP fuers Ticket.
Vorbild ist PSBlitz; gebaut aus den eigenen Funktionen, auf der Instanz wird nichts installiert.

| Abschnitt | Quelle |
|---|---|
| Instance | Eckdaten + `Get-sqmSQLInstanceCheck` |
| Waits | `Get-sqmWaitStatistics` |
| Activity | `Get-sqmWhoIsActive` (ein Snapshot, Blockierungen) |
| OpenTransactions | neu: Benutzertransaktionen ab `-OpenTranMinutes`, mit Log-Verbrauch; `sleeping` + > 10 min = Critical |
| TempDb | `Get-sqmTempDbRecommendation` + groesste TempDB-Verbraucher |
| Databases | `Get-sqmDatabaseHealth` |
| PlanCache | `Get-sqmPlanCacheReport` |
| Indexes | `Get-sqmIndexUsageReport` + `Get-sqmMissingIndexes` |
| FileLatency | `Get-sqmFileLatencyReport` |
| Deadlocks | `Get-sqmDeadlockReport` (`-DeadlockDays`, Standard 15) |
| Security | `Get-sqmSysadminAccounts` |
| Disk | `Get-sqmDiskSpaceReport` (Historie am Standardort, die Prognose laeuft weiter) |

- Jeder Abschnitt laeuft fuer sich: scheitert einer (Rechte, alte Version), steht das im Bericht und
  die anderen laufen weiter. Nur eine unerreichbare Instanz bricht ab (mit `-EnableException` als Ausnahme).
- `-SampleSeconds N` misst Waits und Datei-Latenz live im selben Zeitfenster. `-InDepth` = alle sieben
  Plan-Cache-Metriken und 30 s Messfenster. `-Section`/`-SkipSection`, `-Database`, `-ExportPlans`, `-Zip`.

### Fix: `Get-sqmSQLInstanceCheck` - Max-Server-Memory-Empfehlung um Faktor 1024 zu klein

SMO liefert `Server.PhysicalMemory` bereits in MB, die Funktion teilte nochmals durch 1024. Auf einem
Server mit 64 GB RAM lautete die Empfehlung "58 MB (90% von 64 MB RAM)", und die Toleranzpruefung schlug
bei jedem konfigurierten Wert an. Ausserdem stand bei Cost Threshold for Parallelism "? 50" statt ">= 50".

Getestet: 8 Unit-Tests fuer die Orchestrierung (alle Teilfunktionen gemockt). Live gegen SQL Server 2025
(Container) unter PowerShell 5.1: alle 12 Abschnitte in 17 s mit 5-s-Messfenster, Plan-Export und ZIP;
eine absichtlich offen gehaltene Transaktion wurde erfasst; ein Abschnitt mit ungueltigem Filter schlug
einzeln fehl, der Rest lief weiter; unerreichbare Instanz bricht sauber ab.

## [1.9.169.0] - 2026-10-12

### Neu: Plan-Cache, Index-Nutzung und Datei-Latenz (Luecken gegenueber PSBlitz geschlossen)

Abgleich mit PSBlitz (VladDBA, baut auf Brent Ozars First Responder Kit auf): drei Diagnosen fehlten
in sqmSQLTool ganz, eine war unvollstaendig. Alle neuen Funktionen lesen nur DMVs, auf der
Zielinstanz wird nichts installiert. Rechte: VIEW SERVER STATE.

- **`Get-sqmPlanCacheReport`** (Gegenstueck zu sp_BlitzCache): teuerste Statements im Plan-Cache,
  Top N je Metrik (`-SortBy` CPU, Duration, Reads, Writes, Executions, MemoryGrant, Spills, All).
  Ein Statement, das in mehreren Listen steht, kommt einmal mit allen Raengen (`Ranks`). Dazu Anteil
  am Gesamtverbrauch in Prozent und Befunde aus dem Plan-XML: ImplicitConversion, MissingIndex,
  Spill, KeyLookup, NoJoinPredicate, ParallelPlan. `-ExportPlans` speichert die Plaene als
  `.sqlplan`, die direkt in `Get-sqmPlanInsights -Path` gehen. MemoryGrant/Spills werden auf
  Versionen ohne `total_grant_kb`/`total_spills` mit Warnung uebersprungen. Nur Werte ueber 0
  bekommen einen Rang.
- **`Get-sqmIndexUsageReport`** (Gegenstueck zu sp_BlitzIndex): ungenutzte, doppelte und
  ueberlappende Indizes, Heaps, deaktivierte und hypothetische Indizes. Bei Ueberlappung wird
  geprueft, ob die Include-Spalten im breiteren Index enthalten sind. Unique-Indizes und PKs gelten
  nie als ungenutzt. Laeuft die Instanz kuerzer als `-MinUptimeDays` (7), warnt die Funktion und
  markiert "Unused" als unzuverlaessig. DROP-Vorschlaege stehen ausschliesslich auskommentiert in
  einer `_DropCandidates.sql`; die Funktion aendert nie einen Index.
- **`Get-sqmFileLatencyReport`**: Lese-/Schreiblatenz je Datenbankdatei aus
  `sys.dm_io_virtual_file_stats`, kumuliert seit Start oder als Messung ueber `-SampleSeconds`.
  Bewertung Daten <= 20 ms OK, <= 50 ms Warnung; Log-Schreiben <= 5 ms OK, <= 15 ms Warnung.
  Zusammenfassung je Laufwerk.

### Fix: `Get-sqmDeadlockReport` liest jetzt auch die system_health-.xel-Dateien

Die Hilfe versprach es schon, abgefragt wurde aber nur der Ring-Buffer (wenige MB, oft nur Stunden).
Neuer Parameter `-Source Both|RingBuffer|EventFile`, Standard `Both` mit Entdopplung. Der Pfad kommt
aus dem event_file-Target, funktioniert also auch mit verlegtem LOG-Ordner und unter Linux. Ist die
Datei nicht lesbar, faellt `Both` mit Warnung auf den Ring-Buffer zurueck.

Zweiter Fehler: XEvent-Zeitstempel sind UTC, `-StartTime`/`-EndTime` wurden aber als Ortszeit
verglichen. In Deutschland fehlten dadurch die Deadlocks der letzten ein bis zwei Stunden. Die
Grenzen werden jetzt umgerechnet; `Timestamp` ist Ortszeit, neu `TimestampUtc` der Originalwert.

Getestet: 13 Unit-Tests (Befundlogik, Bewertung, Versionspruefung). Live gegen SQL Server 2025
(Container): alle Index-Befunde an eigens angelegten Testindizes, Plan-Cache mit Plan-Export und
`Get-sqmPlanInsights`, Latenz kumuliert und als 5-s-Messung, ein erzeugter Deadlock. Dabei fand der
Ring-Buffer den Deadlock nicht, die .xel-Datei schon.

## [1.9.168.0] - 2026-10-12

### Neu: Standard-Jobs mit einem Aufruf installieren (`Install-sqmStandardJob`)

Wiederkehrende Aufgaben wie der AlwaysOn-Login-Sync lassen sich jetzt ohne Parameter-Hashtables als
Agent-Job einrichten. Job-Name, Zeitplan und sichere Parameter stehen in einem Katalog,
`Install-sqmStandardJob -List` zeigt ihn.

| Name | Funktion | Defaults |
|---|---|---|
| `AgLoginSync` | `Sync-sqmLoginsToAlwaysOn` | `-Force:$false`, taeglich 02:00, Job `sqmAutoLoginSync` |
| `AgLoginCompare` | `Compare-sqmAlwaysOnLogins` | `-FailOnDrift -OnlyDifferences`, taeglich 06:00, Job `sqmAutoLoginCompare` |

```powershell
Install-sqmStandardJob -Name AgLoginSync -AvailabilityGroupName 'AG_Prod'
```

- **Auf jedem Replikat installieren.** Beide AG-Jobs sind `PrimaryOnly`: der Step prueft zuerst die
  lokale AG-Rolle und endet auf einem Secondary ohne Aktion mit Erfolg. Nach einem Failover
  arbeitet automatisch der neue Primary, kein Job wird rot.
- **Login-Sync ohne `-Force`.** `Sync-sqmLoginsToAlwaysOn` hat `-Force` standardmaessig an,
  `Copy-DbaLogin -Force` ersetzt bestehende Logins per DROP + CREATE. Unbeaufsichtigt hat das
  bereits Logins gekostet (v1.8.19.0). Der Standard-Job legt deshalb nur fehlende Logins an und
  warnt, wenn man `Force = $true` ueber `-Parameters` erzwingt. Wer bisher einen Job mit
  `New-sqmAgentCommandJob` und `Sync-sqmLoginsToAlwaysOn` ohne `Force = $false` angelegt hat,
  laeuft mit DROP + CREATE und sollte auf den Standard-Job umstellen.
- **`New-sqmAgentCommandJob`**: neue Option `PrimaryOnly = $true` je `-Command`-Eintrag (haengt
  `-PrimaryOnly` an den Wrapper-Aufruf). Prueft das Replikat von `Parameters.AvailabilityGroupName`,
  sonst jede AG.
- **`New-sqmAutoLoginSyncJob`** ist jetzt die Kurzform fuer `Install-sqmStandardJob -Name AgLoginSync`
  und kennt die in der Doku beschriebenen Parameter `-AvailabilityGroupName`, `-AuditAdOrphans` und
  `-BackupRetentionDays`. Bisher legte es einen parameterlosen Step auf `jobs\Sync-Job.ps1` an; solche
  Jobs laufen weiter, mit `-Force` neu anlegen zum Umstellen.

Getestet: 10 Unit-Tests (Katalog, Defaults, Ueberschreiben, Force-Warnung, WhatIf, Kurzform). Der
Wrapper-Pfad "nicht Primary" ist live gegen SQL Server 2025 (kein AG) geprueft, auch mit Hochkomma
im AG-Namen. Der Primary-Pfad konnte mangels AG im Labor nicht live laufen.

## [1.9.167.0] - 2026-10-12

### Fix: Login-Sync als Agent-Job haengt nach dem Login-Backup

Praxisfall: Ein mit `New-sqmAgentCommandJob` angelegter Job fuer `Sync-sqmLoginsToAlwaysOn`
(`SafeForceMode = $true`) kam nie zum Ende, auch manuell endete das Log nach "Login-Backup erstellt".
Das Log endet dort nur scheinbar: `Invoke-sqmLogging` schreibt je Funktion eine eigene Datei, ab
dem Backup laeuft `Copy-sqmLogins` und loggt nach `sqmSQLTool_<Datum>_Copy-sqmLogins.log`. Dort
startet bei fehlendem ActiveDirectory-Modul standardmaessig `Install-sqmAdModule`, dessen erste
Methode `Add-WindowsCapability -Online` aus Windows Update/WSUS laedt und auf abgeschotteten
Servern nicht zurueckkehrt.

- **`Copy-sqmLogins`**: In einer unbeaufsichtigten Sitzung (Agent-Job, geplanter Task,
  `-NonInteractive`) wird das fehlende AD-Modul nicht mehr installiert, die AD-Pruefung entfaellt
  mit Warnung im Log. Wer `-AdModuleAction 'Install'` ausdruecklich angibt, installiert weiterhin.
- **`Install-sqmAdModule`**: Auf Windows Server wird die Capability-Methode uebersprungen und direkt
  `Install-WindowsFeature RSAT-AD-PowerShell` (lokale Payload) verwendet. Capability und DISM
  laufen mit Zeitlimit (`-TimeoutSeconds`, Standard 300) statt unbegrenzt.
- **`Sync-sqmLoginsToAlwaysOn`**: Neuer Parameter `-AdModuleAction` (Install/Skip/Abort), wird an
  `Copy-sqmLogins` durchgereicht.

Empfehlung: Auf den AG-Knoten das AD-Modul einmalig interaktiv installieren
(`Install-sqmAdModule`), dann laeuft auch im Job die AD-Pruefung der Windows-Logins.

## [1.9.166.0] - 2026-10-12

### Fix: AG-Datenbanken werden nur und immer auf dem Primary gesichert

Praxisfall: Der LOG-Job aus `New-sqmBackupMaintenanceJob` scheiterte sporadisch auf dem Primary mit
`Operating system error 32` beim Anlegen der `.trn`. `RESTORE HEADERONLY` auf die angeblich belegte
Datei zeigte als Schreiber den Secondary. Ursache: Die Funktion uebergab ohne `-CheckPreferredReplica`
`@OverrideBackupPreference = 'Y'` und rollt den Job auch auf die Secondaries aus. Bei lesbarem
Secondary sicherten deshalb beide Knoten alle 15 Minuten dieselben Datenbanken in denselben Ordner
mit demselben Dateinamen (`Cluster$AG_DB_LOG_<Sekunde>.trn`). Erreichten beide eine Datenbank in
derselben Sekunde, verlor einer.

Neue Regel in allen drei Backup-Wegen, unabhaengig von der AG-Backup-Preference:

- **`New-sqmBackupMaintenanceJob`**: `sqm_BackupUserDatabases` prueft je Datenbank die Rolle des
  lokalen Replikats (`sys.dm_hadr_availability_replica_states`). Auf einem Secondary wird die
  Datenbank vor dem Ola-Aufruf uebersprungen (Zaehler "AG secondary" in Ausgabe und Mail), auf dem
  Primary sichert Ola mit `@OverrideBackupPreference = 'Y'`, eine Preference wie SECONDARY kann den
  Primary also nicht mehr blockieren. Der Job bleibt auf allen Replikaten identisch, nach einem
  Failover sichert automatisch der neue Primary. Alte Job-Steps, die noch
  `@OverrideBackupPreference` uebergeben, laufen weiter, der Wert wird ignoriert.
- **`New-sqmOlaUsrDbBackupJob`**: Die erzeugte Prozedur ruft Ola jetzt immer je Datenbank auf (nicht
  nur mit `-UseExcludeTable`) und wendet dieselbe Rollenpruefung an. `-Databases` versteht dabei
  Olas Syntax: `USER_DATABASES`, `SYSTEM_DATABASES`, `ALL_DATABASES`,
  `AVAILABILITY_GROUP_DATABASES`, Namen, Muster mit `%` und Ausschluesse mit `-`. Kein
  `STRING_SPLIT` mehr, also kein Kompatibilitaetslevel 130 fuer master noetig.
- **`Invoke-sqmUserDatabaseBackup`**: AG-Datenbanken auf einem Secondary bekommen
  `Status = SkippedAgSecondary`, statt dass der ganze Lauf abbricht. Scheitert die Rollenabfrage,
  wird mit Warnung ohne AG-Filter gesichert.
- `-CheckPreferredReplica` ist in beiden Funktionen ohne Wirkung und erzeugt nur eine Warnung. Der
  Schalter bleibt, damit bestehende Skripte nicht brechen.

Bestehende Jobs bekommen die neue Logik erst mit erneutem Aufruf und `-Update` (die Prozedur wird dabei
neu angelegt, bei `New-sqmBackupMaintenanceJob` auch auf den Secondaries).

Getestet live unter PowerShell 5.1 gegen SQL Server 2022 (Container, Ola 2026-09-12): Prozedur mit
altem Step-Aufruf, Ola-Job-Prozedur mit `sqmT166%,-sqmT166_B` (nur `sqmT166_A` gesichert), Rollenabfrage
ohne HADR (0 Zeilen). Ein echter AG-Secondary steht im Labor nicht zur Verfuegung. Neuer Unit-Test
`Invoke-sqmUserDatabaseBackup.Tests.ps1` (4 Faelle, gruen).

## [1.9.165.0] - 2026-10-11

### Fix: Sync-sqmAgNode bricht mit "Parameter 'SqlInstance' nicht gefunden" ab

Alle fuenf Copy-Dba*-Aufrufe (Logins, Jobs, Linked Server, Operatoren, Alerts) wurden mit dem
Verbindungs-Splat `@primaryConn` aufgerufen, also mit `-SqlInstance`/`-SqlCredential`. Die
Copy-Dba*-Befehle kennen nur `-Source`/`-SourceSqlCredential`, deshalb brach schon der erste
Sync-Typ ab und die Funktion hat nie etwas synchronisiert.

- Copy-Dba* bekommt jetzt einen eigenen Splat mit `-Source` (aktueller Primary) und, falls
  angegeben, `-SourceSqlCredential`/`-DestinationSqlCredential`.
- Gleicher Fehler in `Copy-sqmLogins`: die Quell-Credential ging als `-SqlCredential` an
  `Copy-DbaLogin` und brach ab, sobald `-SourceCredential` angegeben war. Jetzt `-SourceSqlCredential`.
- Neuer Unit-Test `Sync-sqmAgNode.Tests.ps1`. Gegen den alten Code reproduziert er genau die
  gemeldete ParameterBindingException, gegen den neuen laeuft er gruen. Parameterbindung aller
  Copy-Dba*-Aufrufe zusaetzlich unter PowerShell 5.1 gegen dbatools 2.9.0 geprueft.

## [1.9.164.0] - 2026-10-11

### Fix: Invoke-sqmRestoreTest meldet bei gestripten Backups falsche Datenmenge und Durchsatz

Restore-DbaDatabase (dbatools 2.9.0) meldet `BackupSize`/`CompressedBackupSize` bei einem
gestripten Backup nur als Anteil EINER Stripe-Datei. Live auf DEV01 gemessen: 3 Stripes, 7,42 MB
Backup, gemeldet 2,47 MB. Der Nachweis zeigte Datenmenge und Durchsatz also um den Faktor der
Stripe-Anzahl zu klein. Liegen mehrere Saetze im selben Medium (NOINIT), meldete dbatools sogar 0.

- Die Groesse kommt jetzt immer aus dem Backup-Header (`RESTORE HEADERONLY`, `SizeSource =
  BackupHeader`), das Restore-Ergebnis ist nur noch Fallback.
- Gezaehlt werden genau die restaurierten Saetze: Position (`WITH FILE = n`) und Datei kommen aus
  dem von dbatools ausgefuehrten RESTORE-Skript. Angehaengte Saetze im selben Medium zaehlen nicht
  mehr mit, Stripes werden ueber `BackupSetGUID` einmal gezaehlt, eine Kette (Full + Diff + Log)
  wird korrekt summiert.
- Live verifiziert auf DEV01: Einzelsatz mit 3 Stripes, Medium mit 2 angehaengten Saetzen, Kette mit
  3/2/1 Dateien (13,21 MB = Summe der Einzelsicherungen).
## [1.9.163.0] - 2026-10-11

### Fix: Invoke-sqmFailover haengt in der GUI, wirkt in der Konsole stumm

- **GUI:** `Invoke-sqmFailover` hat `ConfirmImpact='High'`. `ShouldProcess` fragte deshalb im
  Konsolenfenster *hinter* der GUI nach, der synchrone Run wartete dort unsichtbar und die GUI sah
  eingefroren aus. Show-sqmToolGui fragt jetzt selbst per Dialog nach (gilt fuer alle Befehle mit
  ConfirmImpact >= `$ConfirmPreference`) und uebergibt danach `-Confirm:$false`, das auch
  verschachtelte dbatools-Rueckfragen unterdrueckt. Mit WhatIf kommt keine Rueckfrage.
- **GUI:** `Test-sqmInteractiveSession` liefert bei offener GUI `$false`. Funktionen, die per
  `Read-Host` nachfragen wuerden (z. B. AG-Auswahl bei mehreren AGs), brechen mit klarer Meldung ab,
  statt in der versteckten Konsole zu warten.
- **Konsole:** Failover-Ausfuehrung und Wartezeit standen nur in der Logdatei, die Konsole blieb
  mindestens 30 s stumm. Jetzt Write-Host-Meldungen und ein Countdown (`Write-Progress`) bis zum
  Post-Check.
## [1.9.162.0] - 2026-10-09

### Neu: Invoke-sqmSsrsMigration, Reporting-Services-Projekte umziehen

RDL-Dateien kopieren ist keine Migration. Ein Bericht haengt im Katalog an seinen freigegebenen
Datenquellen und Datasets, nicht am Text in der RDL (Visual Studio deployt mit
TargetDataSourceFolder, im Portal kann jeder umhaengen). Nur die RDL hochzuladen ergibt Berichte,
die ins Leere zeigen, und gespeicherte Kennwoerter von Datenquellen lassen sich ueber keine API
auslesen; sie gehen still verloren.

Die Funktion arbeitet ueber die SSRS REST API v2.0 (SSRS 2017 und neuer, Power BI Report Server)
und laeuft damit unter Windows PowerShell 5.1 und PowerShell 7 gleich:

- **Inventar** eines oder mehrerer Ordner (rekursiv): Ordner, freigegebene Datenquellen,
  freigegebene Datasets, Berichte, verknuepfte Berichte, Ressourcen, Power-BI-Berichte,
  Excel-Arbeitsmappen.
- **Abhaengigkeiten ausserhalb des Ordners** (typisch `/Data Sources`, `/Datasets`) werden erkannt
  und am gleichen Pfad mitgenommen (`-SkipDependencies` schaltet das ab). Referenzen, die schon auf
  der Quelle ins Leere zeigen, werden gemeldet.
- **Plan gegen das Ziel** pro Element: Create, Overwrite, Skip, Typkonflikt. `-AssessOnly` hoert
  hier auf und aendert nichts.
- **Bindungen aus dem Quellkatalog**, nicht aus dem RDL-Text: Nach dem Hochladen werden die
  Datenquellen jedes Berichts und Datasets neu gesetzt, mit auf das Ziel abgebildeten Pfaden.
  Absolute Referenzen in RDL/RSD werden bei `-DestinationFolder` umgeschrieben.
- **`-ConnectionStringMap 'ALT=>NEU'`** fuer freigegebene und eingebettete Datenquellen,
  **`-DataSourceCredential`** liefert gespeicherte Kennwoerter (Zuordnung ueber den gespeicherten
  Benutzernamen). Fehlt ein Kennwort, steht das als Warnung im Plan.
- **Ueberschreiben** (`-Overwrite`) per PATCH auf die vorhandene ID: Abonnements und Verlauf auf
  dem Ziel bleiben dran. Vorhandene Datenquellen bleiben ohne `-OverwriteDataSources` unberuehrt.
  Jedes Ziel-Element wird vor dem Ueberschreiben gesichert (`DestinationBackup\`), der gesamte
  Quellinhalt wird exportiert (`Source\`).
- **`-IncludeSecurity`** uebernimmt die Rechte aller Elemente mit eigener Berechtigung.
- **Pruefung**: Die Bindungen jedes Berichts werden vom Ziel zurueckgelesen und mit der Quelle
  verglichen.
- **Abonnements** werden aufgelistet, nicht kopiert (Besitzer, Zeitplan und Zustellung gehoeren
  zum alten Server).
- Kopie innerhalb eines Servers in einen anderen Ordner geht ebenfalls (`-DestinationFolder`).

Beim Livetest gegen SSRS 2022 ermittelte Eigenheiten der API, die die Funktion abfaengt:

- Eine Datenquelle ohne `IsConnectionStringOverridden = true` wird angelegt, die
  Verbindungszeichenfolge aber kommentarlos verworfen (HTTP 201, Datenquelle danach leer).
- `CredentialRetrieval` nur kleingeschrieben (`store`), sonst HTTP 400.
- Verknuepfte Berichte nur ueber `/LinkedReports`, und dort ist `Path` der Elternordner, bei allen
  anderen Typen der volle Pfad.
- PowerShell 7 verweigert die Windows-Anmeldung ueber `http://` ohne
  `-AllowUnencryptedAuthentication`; der neue REST-Helfer setzt das nur unter PS 7.

Live getestet auf SSRS 2022 (16.0.9760, Katalog im SQL-2025-Container) unter PowerShell 5.1 und 7:
Projekt mit freigegebener Datenquelle unter `/Data Sources`, freigegebenem Dataset, Bericht mit
beiden Referenzen, Bericht mit eingebetteter Datenquelle und gespeichertem Kennwort, verknuepftem
Bericht, Ressource und eigener Ordnerberechtigung, migriert nach `/Migriert/Finanz Ü`. Alle
migrierten Berichte liefern auf dem Ziel Daten (Render als CSV). Dazu: Overwrite (ID bleibt),
neue und ueberschriebene Datenquelle mit Mapping, fehlendes Kennwort, Fehlerpfade. 55 Unit-Tests.

## [1.9.161.0] - 2026-10-09

### Export-/Import-sqmDatabaseLogins: automatisierbar ueber ein Uebergabeverzeichnis

Bisher legte jeder Export eine neue Datei mit Zeitstempel an, und der Import brauchte den genauen
Dateinamen. Fuer einen geplanten Ablauf (Export auf Prod, Kopierjob, Import auf Test) musste man
die passende Datei selbst suchen.

- **`Import-sqmDatabaseLogins -InputPath <Verzeichnis>`**: nimmt die neueste Export-Datei fuer
  `-Database`. Gesucht wird `DatabaseLogins_<Datenbank>_*.sql`, entscheidend ist aber der Header
  der Datei (`-- Datenbank`), weil der Dateiname mehrdeutig sein kann. Sortiert wird nach dem
  Zeitstempel im Dateinamen, nicht nach LastWriteTime (Kopierjobs koennen die aendern). Die
  Quell-Instanz im Namen spielt keine Rolle, ein Export ueber den Listener und einer ueber den
  Knotennamen werden gleich behandelt. Die verwendete Datei steht als erste Ergebniszeile
  (`SelectFile`) im Ergebnis. Ein Dateipfad funktioniert weiter wie bisher.
- **`Export-sqmDatabaseLogins -KeepLatest` (Standard 5)**: Nur beim Export in ein Verzeichnis.
  Nach erfolgreichem Schreiben bleiben die neuesten n Exporte derselben Datenbank und Quelle
  erhalten, aeltere werden geloescht (sie enthalten Passwort-Hashes). `0` behaelt alles.
- **`Import-sqmDatabaseLogins -KeepLatest` (Standard 0)**: dasselbe fuer das Eingangsverzeichnis,
  standardmaessig aus, weil das Verzeichnis meist dem Kopierjob gehoert.
- **Atomares Schreiben**: Der Export schreibt erst `<name>.sql.tmp` und benennt erst danach um.
  Ein parallel laufender Kopierjob oder Import sieht nie eine halbe Datei.
- **Verbindungshinweis**: Bei "Netzwerkpfad nicht gefunden" (bzw. SqlClient-Fehler 40/26) nennen
  Export und Import jetzt die haeufigste Ursache: AG-Name statt Listener-Name angegeben, oder
  abweichender Port ohne `Name,Port`. Der Import verbindet sich vorab einmal und bricht dann sofort
  ab, statt fuer jeden einzelnen Login-Block zu scheitern.
- Zusammenfassung des Imports: "Erfolg" zaehlt nur noch angewendete Logins, nicht Policy-,
  Dateiauswahl- oder Aufraeum-Schritte.
- `Sync-sqmDatabaseLogins` ist unveraendert (arbeitet mit einer eigenen Temp-Datei).

Live getestet auf DEV01 und SQL 2025 (Container) unter Windows PowerShell 5.1: vier Exporte mit
`-KeepLatest 2`, Import aus dem Verzeichnis, Fremddatei mit aehnlichem Namen bleibt unberuehrt,
falscher Instanzname, Sync.

## [1.9.160.0] - 2026-10-08

### GUI: Wiederholmodus (`-Continuous`) von Get-sqmOperationStatus lief nicht

- Mit angehaktem `Continuous` blieb das GUI haengen und zeigte nichts an: Der Run-Button ruft
  die Funktion synchron auf und sammelt die Ausgabe ein, die Endlosschleife kam nie zurueck.
- Jetzt uebernimmt das GUI die Wiederholung selbst: Ein Timer ruft die Funktion alle
  `RefreshSeconds` Sekunden (Standard 5) einmal ohne `-Continuous` auf und ersetzt die Ausgabe.
  Die Kopfzeile zeigt Intervall und Zeit der letzten Aktualisierung.
- Waehrend der Wiederholung heisst der Run-Button "Stop repeat" und beendet sie. Wechsel der
  Funktion oder Schliessen des Fensters beendet sie ebenfalls.
- In der Konsole war `-Continuous` nicht betroffen.

## [1.9.159.0] - 2026-10-07

### Kundenprofil: neuer Standardpfad fuer dbatools

Der Ablageort im Kundenprofil fuer das vorbereitete Ordnerpaar `dbatools` + `dbatools.library` hat sich
geaendert:

- neuer Ordner auf dem per RDP umgeleiteten Laufwerk W, der bisherige bleibt als Rueckfallebene

Angepasst:

- **`Install.ps1`**: prueft der Reihe nach den konfigurierten `DbatoolsSharePath`, den neuen
  Standardpfad (`W:\` und das per RDP umgeleitete Laufwerk W) und zuletzt den alten Pfad. Der erste Ordner mit
  beiden Modulen gewinnt. Ein veralteter `DbatoolsSharePath` in `config.json` fuehrt nicht mehr
  dazu, dass die Freigabe ignoriert wird: es kommt ein Hinweis, der gefundene Pfad wird verwendet
  und in die Konfiguration zurueckgeschrieben. Wird gar nichts gefunden, nennt die Warnung alle
  geprueften Pfade.
- **Modul-Import** (`sqmSQLTool.psm1`): Kundenvorgabe fuer `DbatoolsSharePath` und der
  dbatools-Fallback beim Laden zeigen auf den neuen Pfad, der alte bleibt als Rueckfallebene.
- **Fix im dbatools-Fallback beim Laden**: Der Fallback sortierte alle `dbatools*`-Ordner
  absteigend und importierte den ersten, das war `dbatools.library` statt `dbatools`. Jetzt wird
  die Freigabe fuer die Sitzung vorne in `PSModulePath` eingetragen und regulaer
  `Import-Module dbatools` ausgefuehrt; `dbatools.library` wird dabei mit aufgeloest.
- Pfadpruefung ueber `[IO.Directory]::Exists` statt `Join-Path`/`Test-Path`: ohne Laufwerk `W:`
  bzw. ohne erreichbare RDP-Laufwerksumleitung gab es unter PS 5.1 sonst Fehlermeldungen.
- **`Set-sqmConfig`**: Beispiele in der Hilfe aktualisiert.

## [1.9.158.0] - 2026-10-07

### Update-Pruefung beim Start: neuere Version wird angeboten

Beim ersten Aufruf einer sqmSQLTool-Funktion in einer Sitzung (PowerShell laedt das Modul dann
automatisch) prueft das Modul die Installationsquelle auf eine neuere Version, hoechstens einmal
je `UpdateCheckIntervalHours` (Standard 24). Wird eine gefunden, kommt die Rueckfrage:

- **Ja**: Update sofort installieren. Die neue Version gilt ab der naechsten Sitzung oder nach
  `Import-Module sqmSQLTool -Force`.
- **Nein**: nach Ablauf des Intervalls erneut fragen.
- **Ueberspringen**: diese Version nicht mehr anbieten (die naechste wieder).

Steuerung ueber den neuen Konfigurationsschluessel `UpdateMode`:

- `Set-sqmConfig -UpdateMode Prompt` (Standard): anbieten. In Agent-Jobs, geplanten Tasks und
  `-NonInteractive`-Sitzungen wird nicht geprueft, damit kein Import an einer Rueckfrage haengt.
- `Set-sqmConfig -UpdateMode Auto`: ohne Rueckfrage installieren (bisheriges `AutoUpdate=$true`,
  ein gespeichertes `AutoUpdate=$true` gilt weiterhin als `Auto`).
- `Set-sqmConfig -UpdateMode Off`: nicht pruefen.

Weitere Aenderungen:

- **`Update-sqmModule` ist jetzt exportiert** und manuell aufrufbar.
- **GUI** (`Start-sqmToolGui`): Angebot als MessageBox; nach dem Update laedt die GUI die neue
  Version direkt.
- **Ohne Schreibrechte** auf den Modulordner (AllUsers-Installation ohne Admin) gibt es statt der
  Rueckfrage den Hinweis, `Update-sqmModule` in einer Admin-PowerShell auszufuehren.
- **Fix Versionsordner**: Liegt das Modul in `...\Modules\sqmSQLTool\<Version>\` (so legt
  `Install-Module` es ab), kopierte das Datei-Update die neuen Dateien in den alten
  Versionsordner. Ordnername und Manifestversion passten dann nicht mehr zusammen, PowerShell
  fand das Modul nicht mehr. Die neue Version kommt jetzt in einen eigenen Versionsordner daneben.
- **PSGallery-Check** fragt die Gallery-API direkt ab (5 s Timeout) statt ueber `Find-Module`,
  das auf frischen Rechnern mitten im Import nach dem NuGet-Provider fragte. GitHub-Check mit
  5 s Timeout.
- **Kundenprofil**: `AutoUpdate` wird nicht mehr fest eingeschaltet, dort gilt jetzt ebenfalls
  `Prompt`. Agent-Jobs aktualisieren das Modul damit nicht mehr selbst.
- Tests: `TestHelpers.ps1` setzte die falsche Variable (`MSSQLTOOLS_SKIP_AUTO_UPDATE`), korrekt ist
  `SQMSQLTOOL_SKIP_AUTO_UPDATE` (beide werden akzeptiert).

## [1.9.157.0] - 2026-10-06

### Get-sqmOperationStatus: laufende Operationen wurden nicht angezeigt

- Die Tabelle zeigte bei einem laufenden Backup/Restore nur leere Spalten (ausser `Status`):
  An `Select-Object` gingen nur die Namen der berechneten Spalten (`Type`, `Database`,
  `Progress`, ...), die auf den Objekten nicht existieren. Jetzt werden die berechneten
  Eigenschaften selbst uebergeben.
- Verbindungs- oder Anmeldefehler meldete die Funktion als "Keine aktiven Operationen gefunden",
  weil `Invoke-DbaQuery` ohne `-EnableException` lief. Jetzt erscheint der echte Fehler.
- Restores in der Anfangsphase (`percent_complete` = 0, z. B. Datei-Initialisierung) wurden
  ausgefiltert und fehlen nicht mehr.
- AutoSeed: Der Filter `internal_state_desc IN ('RUNNING','IN_PROGRESS')` traf nie, diese Werte
  liefert `sys.dm_hadr_physical_seeding_stats` nicht. Laufend ist jetzt `end_time_utc IS NULL`.

## [1.9.156.0] - 2026-10-01

### Show-sqmWhoIsActiveMonitor: Filter nach Datenbank, Host und Login

- Neue Filterleiste unter der Instanzzeile mit je einem Feld fuer Datenbank, Host und Login.
- Treffer per Teilstring ohne Beachtung von Gross-/Kleinschreibung, mit `*` oder `?` als
  Platzhaltermuster (z. B. `app*`). Mehrere Felder werden UND-verknuepft.
- Der Filter wirkt sofort auf den angezeigten Snapshot (ohne neue Abfrage) und bleibt bei jedem
  Tick aktiv. Die Statuszeile zeigt dann "x von y Session(s) (gefiltert)".
- "Filter leeren" setzt alle Felder zurueck.
- Nur Anzeige: CSV und HTML-Bericht nach "Stop" enthalten weiterhin alle Sessions.

## [1.9.155.0] - 2026-09-28

### Invoke-sqmFailover: aufgerufen auf einem Secondary wird dieser Secondary das Ziel

Ohne `-TargetReplica` wurde bisher immer der synchrone Secondary mit der kleinsten Redo-Queue
gewaehlt. Bei drei und mehr Knoten konnte ein Aufruf auf SQL02 damit SQL03 zum Primary machen.
Jetzt gilt:

- **Aufgerufen auf einem Secondary:** dieser Knoten wird Ziel. Ist er nicht bereit (nicht
  SYNCHRONOUS_COMMIT/SYNCHRONIZED fuer alle Datenbanken), bricht die Funktion mit Nennung des
  Zustands ab, statt still auf einen anderen Knoten auszuweichen. Die Redo-Queue-Pruefung nimmt
  dabei die groesste Queue ueber alle Datenbanken dieses Knotens.
- **Aufgerufen auf dem Primary:** automatische Auswahl wie bisher.
- **`-TargetReplica`** hat immer Vorrang.

## [1.9.154.0] - 2026-09-28

### Invoke-sqmFailover nach Modulstandard: Instanz, AG und Primary werden selbst ermittelt

- **`-SqlInstance` optional**, Standard ist der aktuelle Rechnername.
- **Instanz ist Secondary:** Statt abzubrechen wird der aktuelle Primary der AG ermittelt
  (`sys.dm_hadr_availability_group_states.primary_replica`, vom Secondary aus lesbar) und der Failover
  von dort ausgefuehrt. Die Rolle wird auf dem ermittelten Primary gegengeprueft. Kennt der Secondary
  keinen Primary (NULL, z. B. keine Verbindung oder kein Quorum), bricht die Funktion ab statt zu raten.
- **`-AvailabilityGroup` optional:** Eine AG vorhanden: wird verwendet. Mehrere: nummerierte Liste mit
  Rueckfrage (leer = Abbruch), in nicht-interaktiven Sitzungen Abbruch mit den AG-Namen, wie bei
  `Add-sqmDatabaseToAG`.
- `Invoke-DbaQuery` laeuft jetzt mit `-EnableException` statt `-ErrorAction Stop`. Vorher wurde ein
  Fehler (auch beim eigentlichen `ALTER AVAILABILITY GROUP ... FAILOVER`) nicht im catch gefangen.
- AG-Namen werden in den Abfragen maskiert (`'` und `]`).
- Neue Unit-Tests (bisher gab es fuer die Funktion keine).

## [1.9.153.0] - 2026-09-28

### Fix: Copy-sqmNTFSPermissions -CreateMissingFolders legte keine Unterordner an

Drei Fehler, alle nachgestellt:

- **Ohne `-Recurse`** wurde nur der oberste Ordner verarbeitet, von den Unterordnern entstand keiner.
  `-CreateMissingFolders` schliesst `-Recurse` jetzt ein. Damit werden auch die Rechte aller Dateien
  und Unterordner kopiert, nicht mehr nur die des obersten Ordners.
- **Relativer Quellpfad** (`-SourcePath "Daten"`): Der relative Pfad jedes Objekts wurde falsch
  berechnet und die komplette Verzeichniskette (`\Users\...\Daten\A`) unter dem Ziel nachgebaut.
  Der Quellpfad wird jetzt vorab auf den vollstaendigen Pfad aufgeloest.
- **Ordnernamen mit `[ ]`** wurden von `-Path` als Wildcard gelesen: Ordner angelegt, ACL nicht
  kopiert. Jetzt durchgehend `-LiteralPath`.

## [1.9.152.0] - 2026-09-28

### Fix: Repair-sqmAlwaysOnDatabases repariert nur noch AGs, in denen die Instanz Primary ist

Bisher wurden alle AGs der Instanz verarbeitet, auch die, in denen sie nur Secondary ist. Dort
haette `Remove-DbaAgDatabase` die lokale Kopie aus der AG genommen und das anschliessende
`Add-DbaAgDatabase` waere gescheitert, die Datenbank waere auf diesem Knoten draussen geblieben.
Secondary-AGs werden jetzt uebersprungen und protokolliert (mit Nennung des tatsaechlichen
Primary). Auch `Invoke-sqmSqlAlwaysOnAutoseeding` wird nur noch fuer die Primary-AGs aufgerufen
statt mit `-All`. Laeuft der Job auf allen Knoten, repariert jeder die AGs, deren Primary er ist.

### Doku: Beispiel in New-sqmAgentCommandJob

Das Zwei-Schritt-Beispiel uebergab `Repair-sqmAlwaysOnDatabases` den Parameter
`AvailabilityGroupName`, den die Funktion nicht hat. Ein so angelegter Job waere am
Parameter-Binding gescheitert. Ersetzt durch `NoReport = $true`.

## [1.9.151.0] - 2026-09-28

### Add-sqmDatabaseToAG: AG-Auswahl automatisch, FULL-Backup nach Umstellung auf Full

- **`-AvailabilityGroup` ist optional.** Ohne Angabe werden die AGs ermittelt, in denen die Instanz
  Primary ist. Genau eine: wird verwendet. Mehrere: nummerierte Liste mit Rueckfrage (leer = Abbruch).
  In einer nicht-interaktiven Sitzung (Agent-Job, `-NonInteractive`) wird nicht gefragt, sondern mit
  der Liste der AG-Namen abgebrochen. Ist die Instanz nirgends Primary, nennt der Fehler den
  tatsaechlichen Primary je AG.
- **FULL-Backup nach `SET RECOVERY FULL`.** Bis zum ersten FULL-Backup fehlt die Log-Chain
  ("pseudo-simple") und `Add-DbaAgDatabase` lehnt die Datenbank ab. Das Backup laeuft jetzt direkt
  nach der Umstellung, und ebenso fuer Datenbanken, die schon Full sind, aber noch nie danach
  gesichert wurden (`last_log_backup_lsn` ist NULL). Ziel: Standard-Backupverzeichnis der Instanz
  oder neu `-BackupPath`. Schlaegt das Backup fehl (Status `BackupFailed`), wird auf den Secondaries
  nichts geloescht und nichts hinzugefuegt.
- `Set-DbaDbRecoveryModel` laeuft jetzt mit `-Confirm:$false -EnableException`: vorher konnte es
  nachfragen, und ein Fehler kam wegen `-ErrorAction Stop` ohne `-EnableException` nicht im catch an.
- Neue private Hilfsfunktion `Test-sqmInteractiveSession`.

## [1.9.150.0] - 2026-09-25

### Fix: Invoke-sqmCollationChange - zwei Fehler

- **Pre-Flight-Check:** `Select-Object -ExpandProperty name -Join ','` ist kein gueltiger Parameter
  (ParameterBindingException "Join"). Tritt genau dann auf, wenn die Instanz AG-Mitglied ist, und
  verdeckte damit die eigentliche Meldung. Jetzt `(...) -join ','`, die AG-Meldung erscheint korrekt.
- **GUI, Button "List..." bei -NewCollation:** Absturz "Cannot convert null to type System.Drawing.Color".
  `GetNewClosure()` erfasst nur lokale Variablen, Farbpalette und `$styleButton` lagen im
  Funktions-Scope und waren im Click-Handler `$null`. Werden jetzt vor dem Handler lokal kopiert.

## [1.9.149.0] - 2026-09-24

### Neu: Invoke-sqmDatabaseStandardization - Datenbanken auf den Hausstandard bringen

Fuenf Schritte pro Benutzerdatenbank, jeder einzeln abschaltbar (`-Skip...`), mit `-WhatIf` und
CSV-Protokoll:

| Schritt | Was passiert |
|---|---|
| FixOrphanUser | User ohne passende SID, aber mit gleichnamigem Login: `ALTER USER ... WITH LOGIN` |
| RemoveUserWithoutLogin | Uebrige User ohne Login: besessene Schemas/Rollen an dbo, dann `DROP USER` (eine Transaktion) |
| CompatibilityLevel | Auf die Stufe der Serverversion anheben (2022 = 160), nie absenken |
| TargetRecoveryTime | `TARGET_RECOVERY_TIME = 60 SECONDS` (einstellbar) |
| DatabaseOwner | sa, ermittelt ueber SID 0x01 (funktioniert auch nach Umbenennung) |

Nicht entfernt werden: User `WITHOUT LOGIN` (Service Broker, Signaturen; nur mit
`-IncludeUsersWithoutLogin`), Contained User, Zertifikats-User, interne `##...##`-User und
**Windows-User, die keinen eigenen Login haben, aber ueber einen Gruppen-Login auf den Server kommen**.
Letzteres prueft `xp_logininfo`; ohne die Pruefung wuerde man einem funktionierenden Konto den
Datenbankzugriff wegnehmen. Offline-, Read-only- und AG-Secondary-Datenbanken werden uebersprungen.

### Invoke-sqmRestoreDatabase ruft die Standardisierung auf

Die bisherigen Schritte 7-9 (Repair-DbaDbOrphanUser, Windows-User ohne Login entfernen, Owner sa)
sind durch den Aufruf von `Invoke-sqmDatabaseStandardization` ersetzt. Neu nach jedem Restore:
Kompatibilitaetsstufe auf Serverniveau und TARGET_RECOVERY_TIME 60 s. Mit `-KeepCompatibilityLevel`
bleibt die Stufe aus dem Backup erhalten (Anwendung noch nicht fuer die neue Stufe freigegeben).

Behobene Schwaechen des alten Schritts 8:
- `DROP USER` lief mit `-ErrorAction SilentlyContinue`. Besass der User ein Schema, scheiterte der
  Drop, gemeldet wurde trotzdem "Success". Jetzt: Schema/Rolle an dbo, Fehler werden als Failed gemeldet.
- Es wurden nur Windows-User/-Gruppen betrachtet, SQL-User ohne Login blieben liegen.
- Windows-User mit Zugriff ueber eine Gruppe wurden geloescht.

Die Aktionsnamen im Ergebnis haben sich geaendert: `FixOrphans`/`RemoveOrphanWindowsLogins`/`SetDbOwner`
heissen jetzt `FixOrphanUser`/`RemoveUserWithoutLogin`/`DatabaseOwner`, dazu `CompatibilityLevel` und
`TargetRecoveryTime` (eine Zeile pro User bzw. Einstellung).

### Fix: Invoke-sqmRestoreDatabase -DatabaseName ohne -BackupFile

Der dokumentierte Aufruf `Invoke-sqmRestoreDatabase -DatabaseName X` (juengste Backupkette aus der
Historie) scheiterte beim Parameter-Binding mit "fehlender Pflichtparameter BackupFile": mit nur
`-DatabaseName` passen alle drei Parametersaetze, PowerShell nahm den Default `SingleFile`.
Default ist jetzt `FromHistory`.

Live gegen DEV01 (SQL 2022) unter PS 5.1 und PS 7 geprueft: alle fuenf Schritte, `-WhatIf` ohne
Aenderung, zweiter Lauf nur Skipped, Gruppenzugriffs-Schutz (temporaerer Login
"Authentifizierte Benutzer"), Namen mit `]` und Hochkomma, Restore mit und ohne
`-KeepCompatibilityLevel`. 20 neue Unit-Tests, gesamte Suite gruen (545 passed).

## [1.9.148.0] - 2026-09-24

### Fix: Get-sqmAgentJobScheduleReport - Zeitplan zeigte bei Weekly keinen Wochentag

Ein Zeitplan "Weekly, Sunday" erschien im HTML-Report nur als `Weekly`, die eigentliche Information
fehlte. Ursache: `freq_interval` (bei Weekly eine Bitmaske der Wochentage) wurde nicht ausgewertet,
`freq_recurrence_factor` und `freq_relative_interval` wurden gar nicht erst abgefragt.

Jetzt vollstaendig:

| Zeitplan | vorher | jetzt |
|---|---|---|
| Weekly, Sonntag 02:30 | `Weekly @ 02:30` | `Weekly on Sunday @ 02:30` |
| alle 2 Wochen Mo+Fr, 06-18 Uhr alle 2 h | `Weekly every 2 hour(s) @ 06:00` | `Weekly (every 2 weeks) on Monday, Friday every 2 hour(s) between 06:00 and 18:00` |
| Monatlich letzter Sonntag | `Monthly (relative)` | `Monthly on the last Sunday @ 05:00` |
| Monatlich Tag 15, alle 3 Monate | `Monthly (day 15)` | `Monthly (every 3 months) on day 15 @ 04:00` |
| Einmalig | `One Time` | `One Time on 2026-10-01 @ 12:00` |

Ausserdem: Startzeit 00:00 wurde bisher unterschlagen (Bedingung `-gt 0`), bei Intervall-Zeitplaenen
wird das Zeitfenster (`active_end_time`) genannt, sofern es nicht der ganze Tag ist.
Live gegen DEV01 unter PS 5.1 verifiziert, 10 neue Unit-Tests fuer den Zeitplantext.
## [1.9.147.0] - 2026-09-22

### Neu: Move-sqmDatabaseFile - Datenbankdateien auf ein anderes Laufwerk verschieben

Bisher gab es dafuer keine Funktion. Der naheliegende Weg ueber dbatools scheidet fuer den
haeufigsten Fall aus: `Move-DbaDbFile` lehnt master, model, msdb und tempdb grundsaetzlich ab
("System database detected as input"), und gerade tempdb ist die Datenbank, die man verschieben
will, wenn ein Laufwerk zu klein wird.

Drei Ablaeufe, je nach Datenbank:

| Datenbank | Ablauf | Dateien kopieren |
|---|---|---|
| Benutzerdatenbank | OFFLINE -> kopieren -> MODIFY FILE -> ONLINE | ja |
| tempdb | MODIFY FILE -> Instanz-Neustart | nein, wird beim Start neu angelegt |
| model / msdb | MODIFY FILE -> Dienst stoppen -> kopieren -> Dienst starten | ja |
| master | abgelehnt, dafuer sind die Startparameter -d/-l/-e zustaendig | - |

Bei tempdb bleiben die alten Dateien sonst als Leichen auf dem alten Laufwerk liegen, weil SQL
Server sie beim Start nicht aufraeumt, sondern am neuen Ort neue anlegt. Die Funktion entfernt
sie nach dem Neustart, aber erst nachdem der neue Pfad per Test-DbaPath bestaetigt ist.

Vorgeprueft wird, bevor irgendetwas veraendert wird:

- Datenbankzustand (ONLINE/OFFLINE, kein Snapshot), AlwaysOn-Mitgliedschaft ueber
  `Get-sqmDatabaseAgMembership` (eine AG-Datenbank laesst sich nicht offline setzen).
- Sichtbarkeit des Zielverzeichnisses **aus Sicht der Instanz** (Test-DbaPath / xp_fileexist).
  Fehlt es, wird es angelegt, die ACL des Quellverzeichnisses uebernommen und dem Dienstkonto
  der Engine explizit Vollzugriff eingeraeumt.
- Schreibprobe: im Zielverzeichnis wird testweise eine 8-MB-Datenbank angelegt und sofort wieder
  verworfen. Erst das beweist, dass das Dienstkonto dort Dateien anlegen darf - eine lesbare ACL
  oder ein sichtbarer Pfad beweisen es nicht. Bei tempdb ist das der entscheidende Test: ein
  nicht beschreibbarer tempdb-Pfad bedeutet, dass die Instanz nach dem Neustart nicht mehr
  hochkommt. Gegen eine echte Engine geprueft, der Fehlerfall meldet
  `CREATE FILE encountered operating system error 5(Access is denied.)`.
- Freier Platz am Ziel gegen die Summe der Dateigroessen plus Puffer (Standard 20 %), ueber
  `Get-DbaDiskSpace` (kennt Mountpoints), Rueckfallebene `xp_fixeddrives`.

Scheitert eine Vorpruefung, wird nichts veraendert. Scheitert das Kopieren mitten im Vorgang,
werden bereits abgesetzte MODIFY FILE zurueckgesetzt und die Datenbank geht mit den alten Pfaden
wieder online. Der SQL Server Agent wird nach einer Dienstaktion in den Zustand von vorher
zurueckversetzt - `Start-DbaService -Type Engine` startet ihn nicht mit, und ein stillschweigend
gestoppter Agent faellt sonst erst auf, wenn nachts die Sicherung ausbleibt.

`-WhatIf` laeuft alle Vorpruefungen durch und zeigt den geplanten Ablauf, ohne etwas zu aendern.

### Hinweis fuer alle Funktionen mit Pfaden auf einem entfernten Server: kein Join-Path

Beim Test aufgefallen und in dieser Funktion vermieden: `Join-Path` loest den Laufwerksbuchstaben
gegen die PSDrives der **aufrufenden** Maschine auf. Fuer ein `G:\...` auf einem entfernten SQL
Server, das es lokal nicht gibt, liefert es einen nicht-terminierenden Fehler und einen LEEREN
String:

```
PS> Join-Path 'G:\TempDB' 'tempdb.mdf'
Join-Path: Laufwerk wurde nicht gefunden. Ein Laufwerk mit dem Namen "G" ist nicht vorhanden.
PS> "'$r'"
''
```

Das haette hier zu `ALTER DATABASE ... FILENAME = N''` gefuehrt. Die Funktion setzt Serverpfade
darum ueber einen eigenen String-Join zusammen (`_CombineServerPath`). `Split-Path -Parent/-Leaf`
ist davon nicht betroffen und funktioniert auch fuer fremde Laufwerke.

## [1.9.146.0] - 2026-09-18

### Fix: Get-sqmDatabaseHealth meldete "(keins)" trotz vorhandenem COPY_ONLY-Backup

Die Backup-Abfrage filterte COPY_ONLY-Sicherungen mit `is_copy_only = 0` komplett weg, so dass
`LastFullBackup` als `(keins)` im Bericht stand, waehrend die SSMS-Datenbankeigenschaften ein
Datum anzeigten. Im Container nachgestellt und gemessen (SQL 2022, frische DB ohne Historie):

| Fall | msdb.dbo.backupset | SMO/SSMS LastBackupDate | alte Health-Abfrage |
|---|---|---|---|
| normales FULL | `type=D, copy_only=False` | Datum | Datum |
| COPY_ONLY FULL | `type=D, copy_only=True` | Datum | keine Zeile -> `(keins)` |
| nur FILEGROUP | `type=F` | leer | keine Zeile |
| DB nach Backup umbenannt | Name passt nicht mehr | leer | keine Zeile |

Nur der COPY_ONLY-Fall erzeugt also den Widerspruch, weil SMO nicht auf `is_copy_only` filtert.

COPY_ONLY zaehlt weiterhin nicht als regulaeres Full, denn es setzt die Differential-Basis nicht
zurueck und bildet keine Wiederherstellungskette. Neu ist nur, dass es benannt statt verschwiegen
wird:

- `LastFullBackup` zeigt `(nur COPY_ONLY: 2026-09-18 06:18)`, wenn es ausschliesslich COPY_ONLY
  gibt, sonst unveraendert das Datum des regulaeren Fulls bzw. `(keins)`.
- Neues Feld `LastCopyOnlyFull` in Objekt, CSV und HTML (Spalte "Nur COPY_ONLY").
- Der TXT-Kopf listet betroffene Datenbanken unter "Nur COPY_ONLY-Full vorhanden".

### Aenderung: Datenbankgroessen im HTML rechtsbuendig mit Tausendertrennung

Die Spalte SizeMB wird als `{0:N1}` der aktuellen Kultur formatiert (z. B. `12.345,6`) und ueber
die neue CSS-Klasse `.num` in `ConvertTo-sqmHtmlReport` rechtsbuendig mit `tabular-nums`
ausgegeben. CSV und TXT liefern weiterhin den unformatierten Zahlwert, damit sie auswertbar
bleiben.

## [1.9.145.0] - 2026-09-17

### Aenderung: -CleanupTime ist jetzt ueberall eine Zahl in STUNDEN

Bisher gab es zwei Einheiten fuer dieselbe Sache: auf PowerShell-Seite ein String mit Suffix
('48h', '7d', '4w', '1m'), im Job-Step und in Olas `@CleanupTime` dagegen eine Zahl in Stunden.
Die Funktion rechnete dazwischen um, was beim Lesen des Job-Steps unnoetig Fragen aufwirft
(`@CleanupTime = 672` - was bedeutet 672?).

`-CleanupTime` ist jetzt in beiden Funktionen ein `[int]` in Stunden, also dieselbe Einheit, die
Ola selbst verwendet, und der Wert wird unveraendert durchgereicht:

- `New-sqmBackupMaintenanceJob -CleanupTime 672` -> `@CleanupTime = 672` im Job-Step.
  Typ-Defaults jetzt als Stunden: FULL 672 (4 Wochen), DIFF 336 (2 Wochen), LOG 48 (2 Tage).
- `Invoke-sqmUserDatabaseBackup -CleanupTime 48` - intern wird daraus fuer
  `Remove-DbaBackup -RetentionPeriod` wieder '48h' gebaut, weil dieses Cmdlet das Suffix-Format
  verlangt. Nach aussen ist die Einheit aber einheitlich Stunden.
- `0` bedeutet in beiden Funktionen "kein Cleanup", genau wie `-NoCleanup`.

Die alte Schreibweise mit Suffix wird abgewiesen (`-CleanupTime '48h'` ist kein gueltiger int).

Im Container als echter Agent-Job geprueft: Defaults 672/336/48 landen korrekt im Job-Step,
`-CleanupTime 24` ebenso, `-NoCleanup` erzeugt `@CleanupTime = NULL` (und wirft dabei nicht mehr
den MetadataError, den ein `ValidateRange(1, ...)` beim Setzen auf 0 ausgeloest hat - die Range
beginnt jetzt bei 0), und die Umrechnung int -> '48h' fuer Remove-DbaBackup loescht eine 10 Tage
alte .bak-Datei und laesst die frische stehen.

## [1.9.144.0] - 2026-09-17

### Aenderung: New-sqmBackupMaintenanceJob — eine generische Prozedur, alle Werte als Parameter im Job-Step

In 1.9.143.0 steckten Verzeichnis, Backup-Typ und Aufbewahrung fest verdrahtet im Prozedur-Rumpf,
und es gab zwei Prozeduren (eine Sync-Prozedur plus eine Run-Prozedur JE JOB). Beides ist weg:

- **Eine einzige generische Prozedur** `master.dbo.sqm_BackupUserDatabases` fuer alle Jobs und
  alle Backup-Typen. Die Sync-Logik der Exclude-Tabelle steckt jetzt in derselben Prozedur
  (`@SyncExcludeTable`), eine zweite Prozedur je Job entfaellt ersatzlos.
- **Keine fest verdrahteten Werte mehr im Prozedur-Rumpf.** Verzeichnis, Backup-Typ,
  Aufbewahrung, Exclude-Tabelle, System-DBs, Verify/Compress/Checksum, AG-Preference und Mail
  sind Parameter.
- **Der Job-Step zeigt alle Werte im Klartext** und laesst sich direkt dort anpassen:

      EXEC master.dbo.[sqm_BackupUserDatabases]
           @BackupType               = N'FULL',
           @Directory                = N'D:\Backup\Usr-db',
           @CleanupTime              = 672,
           @UseExcludeTable          = 1,
           ...

Da die Sync-Logik mit in die Prozedur gewandert ist, hat der Job jetzt nur noch EINEN Step
statt zwei.

Im SQL-2022-Container mit aktiviertem Agent als echter Agent-Job geprueft: genau eine Prozedur
in master, ein Step je Job mit sichtbaren Parametern (@CleanupTime 672 fuer FULL, 48 fuer LOG),
FULL-Job 3 s und LOG-Job 0 s jeweils erfolgreich, eine per sqm_BackupExclude ausgeschlossene
Datenbank blieb korrekt unangetastet, und Olas CommandLog belegt die Einzelaufrufe je Datenbank
mit dem uebergebenen Verzeichnis.

## [1.9.143.0] - 2026-09-17

### Aenderung: New-sqmBackupMaintenanceJob — Logik als Prozeduren in master, Job-Steps sind Einzeiler

Die 1.9.142.0-Umstellung auf T-SQL hat die komplette Logik als langen Skripttext in die
Job-Steps geschrieben (Step 1 ~1.800, Step 2 ~4.000 Zeichen). Beides liegt jetzt als Prozedur
in master, die Job-Steps rufen sie nur noch auf - gleiche Konvention wie in
New-sqmOlaUsrDbBackupJob:

- **Step 1**: `EXEC master.dbo.[sqm_SyncBackupExcludeTable] @IncludeSystemDatabases = 0;` (73 Zeichen).
  Eine gemeinsame Prozedur fuer alle Backup-Typen statt einer Kopie je Job, der System-DB-Filter
  ist ein Parameter.
- **Step 2**: `EXEC master.dbo.[sqm_Run_<JobName>];` (~53 Zeichen). Enthaelt den Cursor, der pro
  Datenbank Olas DatabaseBackup aufruft, je Datenbank in TRY/CATCH.

Beide Prozeduren werden bei jedem Aufruf der Funktion neu angelegt (DROP + CREATE), ein
`-Update`-Lauf aktualisiert also auch die Backup-Logik selbst und nicht nur den Job.

Nebeneffekt der Prozedur-Form: innerhalb einer Prozedur greift Deferred Name Resolution, der
Verweis auf master.dbo.sqm_BackupExclude darf also direkt stehen. Der sp_executesql-Umweg aus
1.9.141.0/1.9.142.0 (noetig, weil ein Ad-hoc-Batch alle Tabellennamen schon beim Parsen bindet)
entfaellt damit in beiden Prozeduren.

Auf DEV01 als echter Agent-Job geprueft, jeweils mit vorher geloeschter sqm_BackupExclude, um
das Anlegen der Prozedur ohne existierende Tabelle mitzutesten: FULL-Job 11 s, alle 19
Benutzerdatenbanken gesichert; LOG-Job 6 s, 15 Log-Sicherungen - also 19 minus 3 Datenbanken im
Recovery Model SIMPLE minus die eine per sqm_BackupExclude ausgeschlossene.

## [1.9.142.0] - 2026-09-17

### Fix: New-sqmBackupMaintenanceJob — beide Steps jetzt reines T-SQL (Ola-Cursor statt PowerShell)

Die eigentliche Ursache fuer "Job startet, kein Backup, kommt nie zurueck": **Step 1** war ein
PowerShell-Step (`Import-Module sqmSQLTool; Sync-sqmBackupExcludeTable`). Der blieb im
PowerShell-Subsystem des SQL Agent haengen und kehrte nie zurueck - und weil Step 1 nie fertig
wurde, lief **Step 2 (das Backup) ueberhaupt nie an**. Genau das erklaert, warum gar kein Backup
entstand und der Job trotzdem ewig "Wird ausgefuehrt" zeigte. Derselbe Befehlstext von Hand in
einer PowerShell-Konsole ausgefuehrt lief immer sauber durch, weil sich dort der Konsolen-Prozess
selbst beendet. Die Fixes in 1.9.140.0 (`exit 0`, `-Confirm $false`) haben daran nichts geaendert.

Beide Steps laufen jetzt im Subsystem **TransactSql**, ganz ohne PowerShell:

- **Step 1** legt `master.dbo.sqm_BackupExclude` bei Bedarf an, traegt neue Datenbanken ein
  (IsActive=1), markiert verschwundene als IsOrphaned=1 und nimmt die Markierung wieder zurueck,
  wenn eine Datenbank zurueckkehrt - alles als T-SQL.
- **Step 2** cursort ueber die Datenbanken und ruft pro Datenbank einzeln Olas
  `master.dbo.DatabaseBackup` auf. Jeder Aufruf steckt in TRY/CATCH: eine fehlschlagende
  Datenbank stoppt den Lauf nicht, der Step faellt erst am Ende aus, wenn mindestens eine
  Datenbank gescheitert ist. Mit `-UseExcludeTable` wird jede Datenbank einzeln gegen
  sqm_BackupExclude geprueft.

Nebeneffekt: der Job braucht das sqmSQLTool-Modul auf dem SQL Server gar nicht mehr, weil in den
Steps nur noch T-SQL steht. Voraussetzung ist jetzt Olas Maintenance Solution auf der Instanz
(`Install-sqmOlaMaintenanceSolution`). `-CleanupTime` ('48h'/'7d'/'4w') wird in Olas
`@CleanupTime` (Stunden) umgerechnet, `-CheckPreferredReplica` auf Olas
`@OverrideBackupPreference` abgebildet, und `-MailTo`/`-MailOnSuccess` per `sp_send_dbmail`
direkt im T-SQL-Step umgesetzt.

Diesmal am echten Fehlerpfad getestet, nicht nur per Query: in einem SQL-2022-Container mit
aktiviertem SQL Agent als **echter Agent-Job** gestartet (FULL und LOG, inkl. korrekt
uebersprungener ausgeschlossener Datenbank), und anschliessend auf DEV01 - Job durchgelaufen in
11 Sekunden, beide Steps "Succeeded", alle 19 Benutzerdatenbanken gesichert.

## [1.9.141.0] - 2026-09-17

### Neu: jobs/OlaBackup-UserDatabases.sql — reines T-SQL statt PowerShell-Subsystem

Auch mit dem exit-0/-Confirm-Fix aus 1.9.140.0 blieb ein Backup-Maintenance-Job als SQL
Agent Job weiterhin haengen (dauerhaft "Wird ausgefuehrt"), obwohl exakt derselbe Step-
Befehlstext manuell in einer PowerShell-Konsole kopiert und ausgefuehrt anstandslos
durchlief. Statt die PowerShell-Subsystem-Ursache weiter einzukreisen, ersetzt dieses neue
Skript den Ansatz vollstaendig: keine PowerShell-Subsystem-Abhaengigkeit mehr, reines
Transact-SQL fuer einen SQL Agent Job-Step vom Typ "Transact-SQL Script (T-SQL)".

Das Skript cursort durch die Kandidaten-Datenbanken (@Databases: ALL_DATABASES /
USER_DATABASES / explizite Liste), prueft optional master.dbo.sqm_BackupExclude pro
Datenbank (Tabelle nicht vorhanden = keine Ausschluesse) und ruft fuer jede nicht
ausgeschlossene Datenbank einzeln Ola Hallengrens `master.dbo.DatabaseBackup` auf. Jeder
Einzelaufruf steckt in TRY/CATCH: eine fehlschlagende Datenbank wird geloggt (RAISERROR)
und die Schleife laeuft weiter, der Job-Step schlaegt erst am Ende fehl, wenn ueberhaupt
mindestens eine Datenbank gescheitert ist - damit die Agent-History korrekt "N Datenbanken
fehlgeschlagen" zeigt, waehrend alle anderen trotzdem gesichert wurden.

Live gegen einen frischen SQL-2022-Testcontainer verifiziert: FULL-Lauf ueber drei
Datenbanken erfolgreich, LOG-Lauf mit sqm_BackupExclude-Ausschluss einer Datenbank
korrekt uebersprungen, und eine gezielt injizierte Einzeldatenbank-Fehlschlag-Simulation
bestaetigt, dass die beiden anderen Datenbanken trotzdem fertig gesichert wurden, bevor
der Job-Step als Ganzes fehlschlaegt.

Ein anfaenglicher Fehler beim Testen wurde dabei selbst gefunden und behoben: ein
direkter Verweis auf master.dbo.sqm_BackupExclude in einem Ad-hoc-Batch (kein Stored-
Procedure-Body) scheitert mit "Invalid object name", sobald die Tabelle nicht existiert -
und zwar unabhaengig davon, ob der referenzierende Codepfad zur Laufzeit ueberhaupt
erreicht wird, weil Ad-hoc-Batches (anders als Stored Procedures) alle Objektnamen beim
Parsen binden. Der Tabellenzugriff laeuft deshalb ueber sp_executesql, das erst beim
tatsaechlichen Ausfuehren aufgeloest wird.

## [1.9.140.0] - 2026-09-17

### Fix: New-sqmBackupMaintenanceJob — Job blieb nach erfolgreichem Lauf haengen

Beide Job-Steps liefen als reiner Befehlstext im PowerShell-Subsystem des SQL Agent, ohne
abschliessendes `exit`. Sobald Step 2 dank der 1.9.137.0-Korrektur tatsaechlich erfolgreich
durchlief (vorher schlug er sofort mit dem ParameterBindingException-Fehler fehl und der
Prozess beendete sich dadurch schnell von selbst), blieb der Job-Prozess danach manchmal
haengen, obwohl das eigentliche Skript laengst fertig war - vermutlich durch SMO-
Connection-Pooling aus `Connect-DbaInstance`, das den Prozess am Leben haelt. Der Job zeigte
dauerhaft "Wird ausgefuehrt" in der Job-History, ohne je abzuschliessen. Manuelles Ausfuehren
desselben Befehlstexts in einer normalen PowerShell-Konsole zeigte den Effekt nicht, weil sich
dort der Konsolen-Prozess selbst regulaer beendet.

Beide generierten Step-Kommandos enden jetzt explizit mit `exit 0` und setzen `-Confirm $false`
fuer die aufgerufene Funktion - genau das Muster, das `New-sqmAgentCommandJob` (generic-invoke.ps1)
fuer denselben PowerShell-Subsystem-Effekt bereits verwendet.

## [1.9.139.0] - 2026-09-17

### Neu: -CleanupTime — automatisches Aufraeumen alter Backup-Dateien

Weder `Invoke-sqmUserDatabaseBackup` noch `New-sqmBackupMaintenanceJob` hatten bisher eine
Retention-/Aufraeum-Funktion. Besonders fuer LOG-Jobs (jetzt standardmaessig alle 15 Minuten,
siehe 1.9.138.0) fuellt sich das Backup-Verzeichnis ohne Aufraeumung entsprechend schnell.

`Invoke-sqmUserDatabaseBackup` bekommt einen neuen `-CleanupTime`-Parameter (Format wie bei
dbatools `Remove-DbaBackup`: '48h', '7d', '4w', '1m'). Wenn gesetzt, werden nach dem Backup
alle Dateien MIT DERSELBEN Endung dieses Laufs (.bak fuer FULL/DIFF, .trn fuer LOG) im
BackupPath entfernt, die aelter als die angegebene Periode sind - ueber `Remove-DbaBackup`.
Ohne `-CleanupTime` bleibt das Verhalten wie bisher (keine Aufraeumung).

`New-sqmBackupMaintenanceJob` reicht `-CleanupTime` an Step 2 durch und setzt bei fehlender
Angabe automatisch einen typabhaengigen Default: FULL 4 Wochen, DIFF 2 Wochen, LOG 48 Stunden.
`-NoCleanup` deaktiviert die Aufraeumung fuer den erzeugten Job vollstaendig.

Live gegen DEV01 verifiziert: eine 10 Tage alte .trn-Datei wurde bei `-CleanupTime "48h"`
entfernt, eine gleich alte .bak-Datei im selben Verzeichnis blieb unangetastet (nur die
Endung des jeweiligen BackupType wird angefasst).

## [1.9.138.0] - 2026-09-17

### Aenderung: New-sqmBackupMaintenanceJob — neue Default-Zeitplaene je BackupType

FULL laeuft jetzt standardmaessig taeglich um 20:15 statt nur sonntags um 20:00. LOG laeuft
standardmaessig alle 15 Minuten rund um die Uhr (Start 00:00) statt einmalig um 20:00 -
vorher haette der reine Default fuer -BackupType LOG (ScheduleIntervalMinutes=0) ueberhaupt
keine wiederkehrende Sicherung erzeugt. DIFF bleibt unveraendert (Montag-Samstag, 20:00).

Alle drei Defaults gelten weiterhin nur, wenn -ScheduleDays/-ScheduleTime/
-ScheduleIntervalMinutes nicht explizit angegeben werden.

## [1.9.137.0] - 2026-09-17

### Fix: New-sqmBackupMaintenanceJob — LOG-Job sicherte per FULL statt Transaktionsprotokoll

`New-sqmBackupMaintenanceJob -BackupType LOG` legte einen Job-Step namens
`Backup-UserDatabases-LOG` an, dessen tatsaechlicher Befehl aber immer eine FULL-Sicherung
ausloeste: `Invoke-sqmUserDatabaseBackup` kannte gar keinen `-BackupType`-Parameter und
sicherte intern hart verdrahtet mit `Type = 'Full'`. Ein mit `-ScheduleIntervalMinutes 15`
eingerichteter "LOG"-Job haette also alle 15 Minuten eine volle Datenbanksicherung
ausgefuehrt statt einer Transaktionsprotokollsicherung.

`Invoke-sqmUserDatabaseBackup` hat jetzt einen echten `-BackupType`-Parameter
(`FULL`/`DIFF`/`LOG`, Default `FULL`), der auf `Backup-DbaDatabase -Type`
(`Full`/`Differential`/`Log`) abgebildet wird. LOG-Sicherungen werden mit der Endung
`.trn` geschrieben (FULL/DIFF weiterhin `.bak`), passend zur ueberall sonst im Modul
verwendeten Konvention. `New-sqmBackupMaintenanceJob` reicht den gewaehlten `-BackupType`
jetzt tatsaechlich durch, statt ihn im Step-2-Kommando auf `'FULL'` zu ueberschreiben.

Live gegen DEV01 verifiziert: `-BackupType FULL` erzeugt eine `.bak`-Datei (Backupset-Typ
`D`), `-BackupType LOG` eine `.trn`-Datei (Backupset-Typ `L`).

## [1.9.136.0] - 2026-09-16

### Fix: Invoke-sqmCollationChange — Bereitschaftserkennung durch fremde Verbindung blockiert

Waehrend `sqlservr.exe -m ...` im Single-User-Modus lief, ermittelte die Bereitschaftserkennung
den ERRORLOG-Pfad ueber eine eigene SQL-Verbindung (`Invoke-DbaQuery`/`xp_readerrorlog`). Diese
Verbindung konkurrierte mit jedem anderen Client, der sich zufaellig genau in diesem Moment mit
der Instanz verbinden wollte - Single-User-Modus laesst nur eine einzige Verbindung zu. Gewann
der fremde Client (im Feld beobachtet: `NLB-PROD\izeyl24`, abgewiesen mit "Server is in
single-user mode"), blieb `$errorlogPath` dauerhaft `$null`, die Bereitschaftserkennung lief nie
an und die Funktion wartete bis zum `-StartupTimeoutSeconds`-Timeout und killte den Prozess -
obwohl der Collation-Rebuild selbst laengst durchgelaufen sein konnte.

Der ERRORLOG-Pfad wird jetzt bereits im Pre-Flight-Check ermittelt, waehrend die Instanz noch
normal laeuft (Registry-Startparameter `-e`, mit `Get-DbaErrorLogConfig` als Fallback). Die
Warteschleife braucht danach keine SQL-Verbindung mehr und ist damit gegen fremde
Verbindungsversuche waehrend des Single-User-Fensters immun.

## [1.9.135.0] - 2026-09-15

### Neu: Test-sqmDiscoveryAccess — wiederkehrende Pruefung fuer Inventarisierungs-Konten

Werkzeuge wie ServiceNow Discovery, SCOM oder ein authentifizierter Schwachstellenscanner
verbinden sich mit einem eigenen Dienstkonto. Fehlt dieses Konto auf einer Instanz, scheitert
die Erfassung aus Sicht des DBA lautlos. Bei ServiceNow ist der Schaden dauerhaft: ein CI, das
einmal als "absent" markiert wurde, kehrt nicht von selbst in den aktiven Status zurueck, auch
wenn der naechste Scan wieder laeuft. Bisher fiel so etwas erst auf, wenn jemand die CMDB
anzweifelte.

`Test-sqmDiscoveryAccess` prueft das ueber eine ganze Serverliste hinweg, rein lesend und ohne
jede Aenderung an den geprueften Instanzen. Pro Instanz wird gemeldet, ob das Login existiert,
aktiviert ist und nicht per DENY von CONNECT SQL ausgesperrt wurde, ob es Mitglied der
erwarteten Serverrolle ist, und welche effektiven Serverberechtigungen es tatsaechlich besitzt.

Die effektive Berechtigung wird nicht geraten, sondern aus drei Quellen zusammengesetzt:
direkte GRANTs, jede Serverrolle in der das Login steckt (rekursiv aufgeloest, Rollen koennen
verschachtelt sein) und die Rolle `public`. DENY schlaegt dabei GRANT, deshalb wird DENY
separat geprueft statt nur die Existenz eines GRANT.

Daraus leitet die Funktion eine `DiscoveryLevel`-Stufe ab, also das, was das sammelnde Werkzeug
wirklich sieht: `None`, `ServerOnly`, `Databases`, `DatabaseDetails` oder `Full`. Ueber
`-RequiredLevel` wird die Sollstufe vorgegeben, alles darunter gilt als Fehler.

Zwei Faelle, die in der Praxis besonders schwer zu finden sind, werden ausdruecklich erkannt:

- `VIEW ANY DATABASE` ist im SQL Server standardmaessig an `public` vergeben. Genau deshalb
  reicht ein blosses Login, um alle Datenbanken aufzulisten. Wurde das Recht im Rahmen einer
  Haertung von `public` entzogen oder dem Login per DENY gesperrt, sieht das Konto nur noch
  master und tempdb, und zwar ohne jede Fehlermeldung. Die Funktion unterscheidet beide
  Ursachen.
- Ohne `VIEW ANY DEFINITION` liefert `sys.master_files` null Zeilen statt eines Fehlers.
  Datenbankgroessen und Dateipfade bleiben leer, die Erfassung meldet trotzdem Erfolg.

Ebenfalls gemeldet wird der umgekehrte Fall: ein Discovery-Konto mit `sysadmin` ist
ueberberechtigt, fuer keine der Sammelabfragen erforderlich und gehoert reduziert.

Ab SQL Server 2022 meldet der Server fehlende DMV-Rechte als `VIEW SERVER PERFORMANCE STATE`
statt `VIEW SERVER STATE`. Beide Schreibweisen werden ausgewertet, und der Hinweistext nennt
die Variante passend zur Version der geprueften Instanz.

Ausgabe als TXT- und HTML-Bericht unter `<Get-sqmDefaultOutputPath>\DiscoveryAccess`, zusaetzlich
als Objekte fuer die Weiterverarbeitung. `-SqlInstance` ist pipelinefaehig, eine Serverliste aus
einer Datei laesst sich also direkt durchreichen.

Abgrenzung: Bezieht ein Konto seinen Zugriff ueber ein AD-*Gruppen*-Login statt ueber ein eigenes
Login, meldet diese Funktion es als fehlend. Die Aufloesung verschachtelter AD-Gruppen ist
Aufgabe von `Test-sqmLoginGroupAccess` und setzt einen erreichbaren Domaenencontroller voraus.

Live gegen DEV01 geprueft, mit sieben Szenarien: fehlendes Login, nur Login, fehlendes
VIEW ANY DEFINITION, vollstaendige Rolle, falsche Rollenmitgliedschaft, sysadmin-Ueberberechtigung
und DENY VIEW ANY DATABASE. Zusaetzlich der Mehrinstanzlauf ueber die Pipeline mit einer nicht
erreichbaren Instanz.


## [1.9.134.0] - 2026-09-15

### Laufzeitfehler "The term 'if' is not recognized" in zwei Funktionen behoben

`Test-sqmLoginGroupAccess` brach am Ende jedes Laufs mit einer `CommandNotFoundException`
fuer `if` ab, und zwar erst beim Schreiben des TXT-Berichts, also nachdem die gesamte
AD- und SQL-Pruefung bereits gelaufen war. Ursache: in der `-f`-Formatzeile standen drei
Bedingungen als `(if ... )` statt `$(if ... )`. Runde Klammern eroeffnen in PowerShell einen
Pipeline-Kontext, in dem `if` kein Schluesselwort mehr ist, sondern als Kommandoname
interpretiert wird. Das faellt beim Parsen nicht auf, sondern erst, wenn die Zeile ausgefuehrt
wird.

Dasselbe Muster steckte in `Get-sqmCertificateReport` als `return if (...) { } else { }`:
auch `return` nimmt eine Pipeline entgegen, also galt dort dieselbe Falle. Getroffen haette
es jeden Lauf, bei dem ein Endpoint-Zertifikat klassifiziert werden musste. Ersetzt durch
`if (...) { return ... }` plus abschliessendem `return`.

Zur Absicherung wurden alle Dateien unter `Public\` und `Private\` per AST daraufhin
durchsucht, ob irgendwo ein Schluesselwort (`if`, `else`, `while`, `switch`, `try`, ...) in
Kommandoposition steht. Nach den beiden Korrekturen: keine weiteren Treffer.

## [1.9.133.0] - 2026-09-12

### `Add-sqmDatabaseToAG` nimmt jetzt auch TDE-verschluesselte Datenbanken

Eine verschluesselte Datenbank ueber Automatic Seeding in eine Availability Group zu bringen
scheiterte bisher an zwei Voraussetzungen, die die Funktion nicht kannte: Seeding
verschluesselter Datenbanken gibt es erst ab SQL Server 2019, und das Zertifikat, an dem der
Datenbank-Verschluesselungsschluessel haengt, muss auf jedem Secondary bereits liegen. Fehlt
eines von beidem, bricht `Add-DbaAgDatabase` ab, nachdem die Funktion die Datenbank auf den
Secondaries schon geloescht hat.

Beides wird jetzt vorab geprueft, und zwar bevor irgendetwas veraendert wird. Der TDE-Zustand
aller Benutzerdatenbanken wird einmal aus `sys.dm_database_encryption_keys` gelesen; nur fuer
eine verschluesselte Datenbank laufen die weiteren Pruefungen. Ist ein Replikat aelter als SQL
2019, wird die Datenbank mit Status `TdeUnsupportedVersion` und Nennung des Knotens
uebersprungen, statt es zu versuchen. Fuer alles Unverschluesselte bleibt der Ablauf
unveraendert, inklusive der Zertifikatsabfragen, die dann gar nicht erst stattfinden.

Neu ist `-SyncTdeCertificate`: das Zertifikat wird vom Primary exportiert
(`BACKUP CERTIFICATE ... WITH PRIVATE KEY`) und auf jedem Secondary erzeugt, dem es fehlt.
Ohne den Schalter meldet die Funktion `TdeCertificateMissing` und nennt die betroffenen Knoten.
Dazu kommen `-TdeCertificateBackupPath`, `-TdeCertificatePassword`, `-TdeMasterKeyPassword`
und `-KeepTdeCertificateBackup`.

Vier Entscheidungen, die den Unterschied zu einem Skript machen:

- **Verglichen wird der Thumbprint, nicht der Name.** SQL Server ordnet den
  Verschluesselungsschluessel ueber den Thumbprint zu; ein Zertifikat, das auf dem Secondary
  anders heisst, ist trotzdem das richtige. Umgekehrt wird ein gleichnamiges Zertifikat mit
  abweichendem Thumbprint nicht ueberschrieben, sondern als `TdeCertificateNameConflict`
  gemeldet.
- **Der Datenbank-Hauptschluessel wird auf dem Secondary mitgeprueft.**
  `CREATE CERTIFICATE ... WITH PRIVATE KEY` verlangt ihn in master. Fehlt er, wird er angelegt,
  sonst scheitert der Import mit einer Meldung, die nach einem Kennwortfehler aussieht.
- **Haengt der Schluessel an einem asymmetrischen Schluessel (EKM, Key Vault),** wird das als
  `TdeEncryptorNotCertificate` gemeldet und nicht als fehlendes Zertifikat. Der Schluessel
  laesst sich nicht als Datei verteilen, dafuer ist der Provider zustaendig.
- **Aufgeraeumt wird nur, was diese Sitzung auch sieht.** Geschrieben hat die Exportdateien das
  Dienstkonto des Primary. Zeigt der Ablagepfad von dort woanders hin als vom aufrufenden
  Rechner, traefe ein Loeschen eine gleichnamige fremde Datei; dann bleiben die Dateien liegen,
  mit Warnung. Sonst werden `.cer` und `.pvk` nach der Verteilung entfernt, weil die `.pvk` den
  privaten Schluessel traegt.

Geprueft: 26 Unit-Tests mit gemockter AG sowie ein Lauf gegen einen echten SQL Server 2022 unter
PowerShell 5.1. Dort wurde die Anweisungsfolge einzeln nachgestellt, an einer TDE-Datenbank mit
einem Zertifikat, dessen Name eine eckige Klammer und dessen Kennwort ein Dollarzeichen und ein
Hochkomma enthaelt: Erkennungsabfrage, Export, Import in eine Datenbank ohne Hauptschluessel
(scheitert erwartungsgemaess), Anlegen des Hauptschluessels, erneuter Import, Abgleich der
Thumbprints. Der Livelauf brachte zwei Befunde, die jetzt im Code stehen: SQL Server lehnt ein
Zertifikat ab, dessen Thumbprint in der Datenbank schon existiert, auch unter anderem Namen -
deshalb wird nur dort erzeugt, wo der Thumbprint wirklich fehlt. Und `NULL` aus dem LEFT JOIN
kommt als `[DBNull]` an, nicht als `$null`, was die Pruefung auf den EKM-Fall stillschweigend
umgangen haette.

Nicht im Labor pruefbar und entsprechend gekennzeichnet: der Seeding-Vorgang selbst. In dieser
Umgebung gibt es keine Availability Group; die AG-Pfade sind ueber Unit-Tests mit gemockten
dbatools-Aufrufen abgedeckt.

## [1.9.132.0] - 2026-09-10

### Neu: `Invoke-sqmSsisCatalogMigration` - SSIS-Katalog auf einen neuen Server umziehen und anheben

Einen SSIS-Katalog umzuziehen ist kein Datenbankumzug. Die SSISDB traegt einen
Datenbank-Hauptschluessel, und jeder empfindliche Wert darin - Kennwoerter in
Verbindungsmanagern, als sensibel markierte Umgebungsvariablen, Projektparameter - haengt an
diesem Schluessel. Ein blosses Backup/Restore setzt eine Datenbank auf den neuen Server, deren
Hauptschluessel der neue Server nicht oeffnen kann; das faellt nicht beim Restore auf, sondern
erst beim Ausfuehren der Pakete. Dazu kommt: der Restore schaltet TRUSTWORTHY ab, macht den
wiederherstellenden Login zum Eigentuemer und laesst den Katalog auf der Schemaversion des ALTEN
Servers stehen.

Die Funktion faehrt die vollstaendige Abfolge in einem Lauf und protokolliert jeden Schritt:
Bewertung von Quelle und Ziel (Inventar, Schemaversion, Schluesselzustand, TRUSTWORTHY,
Eigentuemer, CLR, Wartungsjob, `sp_ssis_startup`), Sicherung von Hauptschluessel und Datenbank,
Anlegen des Katalogs auf dem Ziel, Restore, Nacharbeit (TRUSTWORTHY, Eigentuemer, Umschluesseln
auf den Service Master Key des Ziels, `catalog.startup`, verwaiste Benutzer) und schliesslich der
Schemavergleich. Die Quelle wird dabei nie veraendert; sie bleibt online, es laufen nur Lesezugriffe
und zwei Sicherungen.

Drei Entscheidungen, die den Unterschied zu einem Skript machen:

- **`-AssessOnly` als eigener Einstieg.** Erst planen, dann umziehen. Der Bewertungslauf meldet
  jeden Blocker (keine SSISDB, aelteres Ziel, vorhandene SSISDB ohne `-Force`, unlesbare
  Katalogsichten) und aendert nichts.
- **Das Master-Key-Kennwort wird VOR dem ersten Schreibzugriff gegen die Quelle geprueft**, indem
  der Schluessel geoeffnet und wieder geschlossen wird. Sonst laeuft die Migration bis zum
  Zielserver durch und scheitert erst beim Umschluesseln. Geprueft wird ueber den Erfolg des
  Oeffnens, nicht ueber den Fehlertext - der ist je nach Sprachversion des Servers anders.
- **Kein fest verdrahtetes Versionsschema.** Massstab fuer "Upgrade noetig?" ist die Schemaversion
  des Katalogs, den der Zielserver selbst kurz zuvor angelegt hat. Die wird vor dem Restore
  gemerkt und danach mit der wiederhergestellten verglichen. `-UpgradeCatalog` stoesst
  `ISDBUpgradeWizard.exe` an und prueft anschliessend die Schemaversion nach: ein wirkungsloser
  Lauf wird als Fehler gemeldet, nicht als Erfolg.

Der Restore selbst geht an `Invoke-sqmRestoreDatabase` - damit gilt auch hier die erprobte
Behandlung von Exclusive Access (SINGLE_USER, Fremdsessions beenden, Wiederholung), und es gibt
weiterhin nur eine Stelle im Modul, die `RESTORE DATABASE` ausfuehrt. Der Scan nach Agent-Jobs, die
nach dem Umzug umgehaengt werden muessen, nutzt `Find-sqmAgentJobReference`.

Geprueft: 53 Unit-Tests plus Laeufe gegen einen echten SQL Server 2022 unter PowerShell 5.1. Die
Anweisungsfolge zum Umschluesseln (`BACKUP MASTER KEY`, `OPEN` + `ALTER MASTER KEY ADD ENCRYPTION
BY SERVICE MASTER KEY`, `RESTORE MASTER KEY`) wurde dort einzeln nachgestellt; dabei kam heraus,
dass `RESTORE MASTER KEY` allein NICHT genuegt (`is_master_key_encrypted_by_server` bleibt danach
0) und ueber einen vorhandenen Schluessel nur mit FORCE laeuft - beides steckt jetzt in der
Funktion. Ein zweiter Befund kam aus dem Livelauf: die Pruefung des Hauptschluessels hing an
derselben Abfrage wie die Katalogsichten, sodass bei beschaedigtem Katalog ausgerechnet die
Kennwortpruefung stillschweigend uebersprungen wurde. Beide Abfragen sind jetzt getrennt, mit
Regressionstest.

Nicht im Labor pruefbar und entsprechend gekennzeichnet: das Anlegen des Katalogs, der Restore
einer echten SSISDB und der Aufruf des Upgrade-Assistenten - auf keinem Rechner dieser Umgebung
ist Integration Services installiert.

## [1.9.131.0] - 2026-09-10

### Neu: `Find-sqmAgentJobReference` - welcher Agent-Job ruft diese Prozedur auf?

Die Frage kommt vor jedem Aufraeumen: Eine Prozedur soll geloescht oder umbenannt werden, eine
Datenbank soll weg, oder eine Tabelle wird nachts leer und keine Anwendung will es gewesen sein.
Bisher hiess die Antwort SSMS oeffnen und die Jobs durchklicken.

`Find-sqmAgentJobReference` liest alle Jobsteps aus `msdb.dbo.sysjobsteps` und meldet je
gefundenen Step eine Zeile: Job, Step, Subsystem, Zeitplan, letzter Lauf, Fundzeile mit
Zeilennummer. Gesucht wird nach Objektname (`-ObjectName`, mit Wildcards und optional schema-
oder datenbankqualifiziert), nach freiem Text (`-SearchText`, auf Wunsch als regulaerer
Ausdruck) und/oder nach Datenbank (`-Database`) - `-Database` allein beantwortet die Frage vor
dem Abschalten einer Datenbank.

Bewusst KEINE serverseitige `command LIKE '%name%'`-Suche: LIKE behandelt `_` als Platzhalter,
und Prozedurnamen mit Unterstrich sind der Normalfall - `usp_LoadSales` wuerde auch
`uspXLoadYSales` finden. LIKE kennt ausserdem keine Wortgrenze und wuerde `usp_LoadSalesArchive`
mitliefern. Der Abgleich laeuft daher in PowerShell ueber Identifier-Grenzen, die auch die
Klammerschreibweise `[dbo].[usp_LoadSales]` erfassen.

Ein Textfund allein ist kein Beweis fuer einen Aufruf, deshalb wird jeder Fund eingeordnet:
`CallType` 'Execute' (der Name steht hinter EXEC/EXECUTE), 'Reference' (nur erwaehnt, etwa in
dynamischem SQL oder als Tabellenname) oder 'Text' (Treffer aus `-SearchText`), dazu
`InComment`, wenn die Fundstelle in einem Kommentar steht. Die Datenbank des Treffers wird aus
`database_name` des Steps, aus `USE <db>`, aus dem Datenbankteil dreiteiliger Namen sowie aus
`sqlcmd -d` und `-Database` von CmdExec-/PowerShell-Steps aufgeloest. `-VerifyObject` prueft
zusaetzlich in `sys.objects`, ob das aufgerufene Objekt dort ueberhaupt (noch) existiert - damit
wird aus "der Job nennt diesen Namen" ein "der Job ruft eine Prozedur auf, die es nicht mehr
gibt".

Live gegen einen echten SQL Server geprueft. Dabei ist ein Fehler aufgefallen und behoben
worden: msdb speichert einen nie gelaufenen Jobstep mit `last_run_outcome = 0` und
`last_run_date = 0`, und 0 ist zugleich der Code fuer 'Failed' - acht Ola-Jobs ohne Historie
wurden dadurch zunaechst als fehlgeschlagen gemeldet. Massgeblich ist jetzt der Zeitstempel;
ohne Lauf steht 'NeverRun' im Ergebnis.

50 Unit-Tests decken Wortgrenze, Unterstrich-Falle, Klammerschreibweise, Kommentar- und
Erwaehnungserkennung, Datenbankaufloesung, Filter und die Objektpruefung ab. In
`category-map.ps1` und `nlp-synonyms.ps1` registriert.

## [1.9.130.0] — 2026-09-07

### New: `Invoke-sqmPreferredPrimaryCheck` + `New-sqmPreferredPrimaryJob` - AG kehrt selbst auf den gewuenschten Primary-Knoten zurueck

Nach einem Patchwochenende liegt die AG auf dem Knoten, der zufaellig zuletzt rebootet
wurde. Wo ein bestimmter Knoten Primary sein muss, war das bisher Handarbeit:
`Get-sqmAlwaysOnHealthReport` schauen, dann `Invoke-sqmFailover` von Hand.

`Invoke-sqmPreferredPrimaryCheck` vergleicht das aktuelle Primaerreplikat mit dem
vorgegebenen und schwenkt zurueck, wenn das gefahrlos moeglich ist. Es schwenkt NUR, wenn
jede Bedingung erfuellt ist: Ziel ist SECONDARY im SYNCHRONOUS_COMMIT-Modus, alle
AG-Datenbanken sind dort gejoint (Abgleich gegen `sys.availability_databases_cluster` -
faengt die nach dem Patchen nicht wieder gejointe Datenbank ab), SYNCHRONIZED, ONLINE und
nicht suspendiert, Redo-Queue unterhalb der Grenze, SQL Server auf dem Ziel laeuft lange
genug (ein Knoten kurz nach dem Reboot patcht evtl. noch weiter) und das aktuelle
Primaerreplikat haelt seine Rolle lange genug (Flatterschutz gegen das Hineinschwenken in
eine laufende Patchsequenz). Optional zusaetzlich ein Zeitfenster ueber `-AllowedDay` und
`-AllowedTimeStart`/`-AllowedTimeEnd`, z. B. "nur Mo-Fr 06:00-20:00" - damit bleibt das
Patchwochenende selbst unberuehrt.

Greift eine Bedingung nicht, passiert nichts; das Ergebnisobjekt fuehrt jede Pruefung
einzeln mit Begruendung auf. Der Schwenk selbst laeuft ueber `Invoke-sqmFailover`, es gibt
also weiterhin nur eine Stelle mit `ALTER AVAILABILITY GROUP ... FAILOVER` und dieselben
Pre-/Post-Checks wie beim Schwenken von Hand. Ein FORCED Failover wird nie automatisiert:
ist das Primaerreplikat nicht erreichbar, passiert nichts.

`New-sqmPreferredPrimaryJob` legt den passenden Agent-Job an - technisch
`New-sqmAgentCommandJob` (generischer CmdExec-Wrapper mit typisierten Clixml-Parametern)
plus den Minutenzeitplan, den dieser nicht anbietet (Daily + SubdayType Minutes). Fuer die
Einfuehrung `-CheckOnly`: der Job meldet dann nur, was er tun wuerde. `-FailOnBlocked` laesst
den Jobstep rot werden, wenn ein noetiger Schwenk blockiert wurde; ohne den Schalter bleibt
es bei WARNING im Log, damit ein Patchwochenende nicht jeden Lauf rot faerbt.

Beide Funktionen sind in `category-map.ps1` und `nlp-synonyms.ps1` registriert; 57 neue
Unit-Tests decken die Entscheidungslogik mit gemockten DMV-Antworten ab.

## [1.9.129.0] — 2026-09-05

### New: `Show-sqmWhoIsActiveMonitor` — live grid view for `Get-sqmWhoIsActive`

`Get-sqmWhoIsActive`'s own repeat loop only prints a console table and writes
CSV/HTML at the end - not useful while actually watching a server live in the GUI.
`Show-sqmWhoIsActiveMonitor` is a WinForms dialog that shows the current snapshot in
a `DataGridView` and refreshes it automatically every N seconds ("Start"/"Stop", with
an adjustable interval and the same `ShowSleepingSpids` filter). Blocked sessions are
highlighted in red, sessions running/idle 30s+ in yellow - same severity classes as
the HTML report.

"Stop" (or closing the window mid-run) writes a report for that run exactly like
`Get-sqmWhoIsActive` does: the CSV contains every iteration, the HTML report only the
last snapshot - a long-running live session must not turn into a multi-thousand-row
HTML dump.

Refactored the query and report-writing logic that used to live inline in
`Get-sqmWhoIsActive` into two private helpers (`Get-sqmWhoIsActiveSnapshot`,
`Export-sqmWhoIsActiveReport`) so both the CLI/Agent-job function and this new GUI
monitor use the identical DMV query and HTML/CSV format - `Get-sqmWhoIsActive`'s own
behavior/output is unchanged.

## [1.9.128.0] — 2026-09-04

### `Get-sqmWaitStatistics` — tooltips explaining what each wait type means

The HTML report's WaitType column now carries a hover tooltip explaining what the wait
type actually is - independent of the existing threshold-based `Recommendation` column,
which only judges whether the current value is a problem. Backed by a new `WaitDef_*`
glossary in both language resource files, covering all 25 categorized wait types plus
7 common ones that had no category/recommendation entry (`OLEDB`, `BACKUPBUFFER`,
`BACKUPIO`, `BACKUPTHREAD`, `MSQL_XP`, `BUFFERPOOL_SCAN`,
`WAIT_ON_SYNC_STATISTICS_REFRESH`); any other wait type falls back to a generic
"see Microsoft/SQLskills docs" tooltip instead of showing nothing. The definition is
also returned as a new `Definition` property on the result objects (and therefore in
the CSV export). Switched the HTML body from `ConvertTo-Html -Fragment` to a hand-built
table, since a tooltip needs a `title` attribute `ConvertTo-Html` has no way to add.

Live-verified against DEV01: categorized types (`CXSYNC_PORT`, `WRITELOG`, ...) show
their specific explanation, uncategorized ones (`PREEMPTIVE_OS_QUERYREGISTRY`,
`LOGBUFFER`, ...) fall back cleanly, and the generated HTML properly encodes
apostrophes inside the `title` attribute.

## [1.9.127.0] — 2026-09-04

### New: `Get-sqmWhoIsActive` — sp_whoisactive-style live session monitor, repeatable

Shows currently active/blocked sessions (SPID, login/host/program, database, status,
blocking SPID, wait info, elapsed time, CPU/reads/writes, tempdb allocation, running
SQL statement) similar to Adam Machanic's `sp_whoisactive`, built entirely from DMVs
(`sys.dm_exec_sessions`/`dm_exec_requests`/`dm_exec_sql_text`/`dm_db_session_space_usage`)
so no stored procedure needs to be installed on the target instance.

`-ShowSleepingSpids` mirrors `sp_whoisactive`'s `@show_sleeping_spids` (0 = active only,
1 = active + open transactions [default], 2 = all user sessions). New relative to
`sp_whoisactive` itself: `-RepeatIntervalSeconds`/`-RepeatCount`/`-DurationMinutes` turn
it into a refreshing live monitor (client-side loop, since the stored proc has no
built-in repeat), printing a table per snapshot and collecting every snapshot into one
CSV plus an HTML report of the last snapshot at the end - including when a long-running
loop is cancelled with Ctrl+C.

## [1.9.126.0] — 2026-09-03

### New: `Repair-sqmSsasSerializeError` — fixes the known SSAS "ASDatabase::Serialize" internal error

Addresses a documented SSAS bug (Microsoft Q&A 1350375): deploying an XMLA `<Create>`/`<Alter>`
script fails with `Internal error: An unexpected error occurred (file 'pcserialize.cpp', line
1535, function 'ASDatabase::Serialize')`, most commonly reported on instances that are part of
an Always On Availability Group. The confirmed fix is removing the undocumented
`<Gen2ServerKey>` element from `msmdsrv.ini` and restarting the SSAS service.

Uses the same instance/config-file discovery as `Get-`/`Set-sqmSsasDeploymentMode` (Windows
service command line `-s` switch, XML load with whitespace preserved to keep the diff minimal).
Idempotent - a second run reports `NotPresent` instead of re-touching the file. Backs up
`msmdsrv.ini` before writing, supports `-WhatIf`/`-Confirm`, and takes `-RestartService` to
apply the fix immediately instead of leaving it for the next manual restart.

Not live-tested against DEV01 - the lab has no SSAS instance installed. Verified only by
reading the XML structure `Set-sqmSsasDeploymentMode` already parses successfully in production.

## [1.9.125.0] — 2026-09-01

### Fix: `Compare-sqmServerConfiguration` meldet Verbindungsfehler, statt `$null` zu liefern

Scheiterte `Connect-DbaInstance` fuer eine der beiden Instanzen (z.B. Firewall blockiert den Port),
landete das nur im aeusseren catch: Eintrag in die Logdatei, `return $null`, nichts auf der Konsole
und kein Ergebnisobjekt, das der Aufrufer auswerten koennte - eine stille Sackgasse.

Quelle und Ziel werden jetzt einzeln verbunden und einzeln abgefangen, die Meldung nennt also die
nicht erreichbare Instanz. Dieser Pfad und der allgemeine catch schreiben jetzt `Write-Error`
(sichtbar auch ohne `-EnableException`) und liefern eine Ergebnisliste mit einer
`Critical`-Zeile `Connection`, die den Fehler beschreibt, statt `$null`.

## [1.9.124.0] — 2026-09-01

### Fix: Leerzeichen hinter `-q` machte den Collation-Rebuild zur stillen Nulloperation

Ein realer Server lieferte nach zwei vorherigen Korrekturen (1.9.121.0 Readiness-Retry,
1.9.122.0 Stream-Drain) exakt denselben Fehler: gleiche Warnung "The system cannot find the file
specified", gleicher Abbruch bei der abschliessenden Pruefung. Beide Korrekturen betrafen das
Timing rund um `sqlservr.exe`, keine hat am Ergebnis etwas geaendert. Das hiess: der eigentliche
Rebuild lief gar nicht, unabhaengig vom Timing.

`sqlservr.exe` hat einen eigenen Argument-Parser, kein getopt: Schalter mit Wert (`-d`, `-e`,
`-l` und ebenso `-q`) verlangen den Wert **ohne Leerzeichen**. Der Code uebergab `-q "$NewCollation"`
mit Leerzeichen. Das wird sehr wahrscheinlich als leeres `-q` plus unbekanntes Zusatzargument
gelesen, `sqlservr.exe` startet dann normal im Single-User-Modus und baut nichts um.

Fix: `-q"$NewCollation"` ohne Leerzeichen, so wie `sqlservr.exe` es erwartet.

## [1.9.123.0] — 2026-09-01

### Fix: Empfehlung fuer "max server memory" auf Hosts mit mehreren Instanzen aufteilen

`Set-sqmMaxMemory` und `Test-sqmMaxMemory` berechneten den empfohlenen Wert als Prozentsatz des
**gesamten** Arbeitsspeichers, ohne andere Instanzen auf demselben Host zu kennen. Laufen dort
mehrere Engine-Instanzen, ueberbucht derselbe Prozentsatz pro Instanz den Speicher massiv (zwei
Instanzen mit je 90 % = 180 %), und `Test-sqmMaxMemory` meldete einen korrekt aufgeteilten Wert
als `TooLow`, weil auch das Toleranzband gegen den Gesamtspeicher gerechnet wurde.

Neu: `Get-sqmHostEngineInstanceCount` (Private) zaehlt die Engine-Instanzen eines Hosts ueber
`Get-DbaService`, mit Rueckfall auf `Get-Service` (MSSQLSERVER / MSSQL$<Name>), wenn der Host die
lokale Maschine ist und `Get-DbaService` nicht verfuegbar ist (z.B. WinRM gesperrt). Beide
oeffentlichen Funktionen teilen das Speicherbudget (und die Toleranzgrenzen) durch diese Anzahl.
Neuer Parameter `-InstanceCount` uebersteuert die automatische Erkennung.

## [1.9.122.0] — 2026-09-01

### Fix: wahrscheinlicher Haenger beim Collation-Rebuild (umgeleitete Streams nie gelesen)

Die ausfuehrliche Ausgabe eines realen Laufs zeigte `xp_readerrorlog` mit "The system cannot find
the file specified", dem klassischen Named-Pipes-Fehler 2: es hat nie jemand zugehoert. Dazu kam:
`RedirectStandardOutput` und `RedirectStandardError` waren fuer `sqlservr.exe` gesetzt, wurden
aber nirgends gelesen. Der .NET-Pipe-Puffer fasst nur wenige KB, `sqlservr.exe` mit
`-T4022 -T3659` erzeugt beim `-q`-Rebuild weit mehr. Ist der Puffer voll, blockiert der Prozess
beim naechsten Schreibversuch und haengt bis zum Ablauf von `-StartupTimeoutSeconds`. `Kill()`
bricht den Rebuild dann mittendrin ab, der Dienst startet unauffaellig mit der **alten**
Collation, und erst die abschliessende Pruefung wirft.

Fix: beide Streams werden asynchron geleert (`OutputDataReceived`/`ErrorDataReceived` mit
`BeginOutputReadLine`/`BeginErrorReadLine`), die mitgeschnittene Ausgabe wird protokolliert und in
der Timeout-Warnung aus 1.9.121.0 angezeigt. Ein naechster Fehlschlag zeigt so die Diagnose von
`sqlservr.exe` selbst statt nichts.

## [1.9.121.0] — 2026-09-01

### Fix: Readiness-Erkennung beim Collation-Rebuild und wirkungsloses `-ExcludeDatabase`

`Invoke-sqmCollationChange` suchte die Bereitschaftsmeldung im Errorlog von `sqlservr.exe` genau
einmal, direkt nach `Process.Start()`. Zu diesem Zeitpunkt nimmt die Instanz noch keine
Verbindungen an, die Pruefung scheiterte also fast immer still, und die Readiness-Erkennung griff
nie. Uebrig blieben das Selbstbeenden von `sqlservr.exe` oder ein blinder
`StartupTimeoutSeconds`-Timeout mit anschliessendem `Kill()`, der den Rebuild abbrechen kann,
bevor er festgeschrieben ist. Der Dienst startet dann normal mit der alten Collation, und ausser
dem abschliessenden Pruefungsfehler zeigt nichts das Problem an.

Fix: die Errorlog-Abfrage laeuft jetzt in jedem Poll-Durchlauf statt einmal, und die Funktion
warnt ausdruecklich, wenn der Prozess beendet werden musste, ohne dass je eine Bereitschaftsmeldung
kam, statt bedingungslos gruen "abgeschlossen" zu melden.

Ausserdem war `-ExcludeDatabase` dauerhaft wirkungslos: im inneren `Where-Object` ueberdeckte `$_`
das aeussere Datenbankobjekt mit dem gerade geprueften Muster-String, `$_.Name` war also immer
`$null`, und der Filter schloss nie etwas aus.

## [1.9.120.0] — 2026-09-01

### Fix: GUI-Absturz "Cannot index into a null array" am Collation-Auswahlknopf

Der Click-Handler des "List..."-Knopfs fuer `Invoke-sqmCollationChange` prueft jetzt, ob
`$script:guiState`, `.Controls` und `.Creds` schon befuellt sind. Vorher warf er in
`Show-sqmToolGui.ps1` Zeile 773 "Cannot index into a null array".

## [1.9.119.0] — 2026-09-01

### Neu: `Test-sqmLoginGroupAccess` - Zugriffsprobleme bei AD-Gruppen-Logins diagnostizieren

In Umgebungen, in denen Logins nur als AD-Gruppen angelegt werden (nicht pro Benutzer), fehlt
einem Benutzer, der sich nicht verbinden kann, eines von zwei Dingen: keine seiner AD-Gruppen ist
als Login angelegt (oder der Login ist deaktiviert bzw. hat `CONNECT SQL` verweigert), oder es
gibt einen nutzbaren Login, aber keinen passenden Datenbankbenutzer in der Zieldatenbank.

Die Funktion loest die AD-Gruppen des Benutzers (direkt und verschachtelt) ueber
`Get-sqmADMemberGroups` auf, gleicht sie mit den Windows-Gruppen-Logins in `sys.server_principals`
ab und prueft fuer jeden nutzbaren Login in jeder erreichbaren Datenbank per SID, ob ein
Datenbankbenutzer existiert und in welchen Rollen er ist. Ergebnis ist eine Diagnose
(`NoGroups`/`NoLoginGroup`/`LoginBlocked`/`NoDatabaseAccess`/.../`OK`) plus TXT/HTML/CSV-Reports.

Verifiziert: die T-SQL-Abfragen laufen gegen SQL 2022, und ohne gefundene AD-Gruppen liefert die
Funktion ein sauberes typisiertes Ergebnis statt abzustuerzen. Den Gruppenabgleich selbst konnte
das Labor ohne AD-Domaene nicht durchspielen.

Nachgezogen: doppelte `ErrorAction`-Bindung (Splat mit `ErrorAction=Stop` plus explizites
`-ErrorAction Stop`) entfernt, die unter Windows PowerShell 5.1 abbricht. Der Pre-Push-Hook hatte
das vor dem Push abgefangen.

## [1.9.118.0] — 2026-09-01

### Fix: `Get-sqmADMemberGroups` zeigte den echten Namen des abgefragten Kontos nicht

Der Report loeste den DisplayName fuer jede gefundene **Gruppe** auf, aber nie fuer die abgefragte
Identitaet selbst. Kopf und CSV/HTML zeigten nur den uebergebenen SamAccountName bzw. UPN.

Jetzt wird er auf dieselbe Weise aufgeloest wie bei den Gruppen: `Get-ADObject`, wenn das AD-Modul
da ist (per LDAPFilter statt `Get-ADUser`, weil die Identitaet laut Dokumentation Benutzer, Gruppe
oder Computer sein kann), sonst per LDAP/ADSI. Neue Eigenschaft `DisplayName` am Ergebnisobjekt
und eine Zeile "Real Name" im TXT/HTML-Report.

## [1.9.117.0] — 2026-09-01

### Neu: `Get-sqmSupportedCollations` und Collation-Auswahl in der GUI

`Get-sqmSupportedCollations` fragt `sys.fn_helpcollations()` live auf der Zielinstanz ab.
Collations haengen von Version und Edition ab, eine fest verdrahtete Liste wuerde veralten oder
Werte anbieten, die das Ziel gar nicht kennt.

`Show-sqmToolGui`: `-NewCollation` von `Invoke-sqmCollationChange` bekommt einen "List..."-Knopf
(gleiches Muster wie die vorhandenen Browse-Knoepfe). Er oeffnet eine filterbare Auswahl, befuellt
ueber `Get-sqmSupportedCollations` mit den im Formular eingetragenen `-SqlInstance`/`-SqlCredential`,
und schreibt die Auswahl ins vorhandene Textfeld. Wie die GUI Parameterwerte liest, bleibt
unveraendert, Befehlsaufbau und Ausfuehrung sind nicht beruehrt.

## [1.9.116.0] — 2026-09-01

### Neu: `Get-sqmDatabaseCollationReport` - Collation der Datenbanken gegen die Instanz

Vergleicht die Collation jeder Datenbank mit der Collation der Instanz (die tempdb immer
verwendet) und warnt bei Abweichungen. Die fuehren zu "Cannot resolve collation conflict" bei
tempdb-Operationen sowie bei datenbankuebergreifenden Joins und Vergleichen. Schreibt TXT- und
HTML-Reports wie die uebrigen `Get-sqm*Report`-Funktionen.

## [1.9.115.0] — 2026-08-30

### New: `Register-sqmAuditSession` — Extended Events session for the login/database/metadata audit gap

Creates (if missing) and starts a dedicated Extended Events session covering the categories
a previous blog post on SQL Server auditing methods flagged as a gap: `-FailedLogins`,
`-SuccessfulLogins`, `-DatabaseCreated`, `-DatabaseDropped`, `-MetadataChanges` (schema-level
DDL), each independently selectable, plus `-All`. No new reader was written - every event
collects the same standard actions (`database_name`, `username`, `sql_text`, etc.)
`Invoke-sqmExtendedEvents -Read` already knows how to surface.

Every predicate was verified live against DEV01 rather than assumed, and two assumptions
turned out to be wrong:

- `sys.dm_xe_objects` actually has dedicated `database_created`/`database_dropped` events
  (the auditing blog post claimed no such clean event exists for CREATE/DROP DATABASE - that
  claim was incorrect and needs fixing in the article).
- `object_created`/`object_altered`/`object_deleted` fire twice per statement (start and
  commit/rollback) - filtered to `ddl_phase = 1` (commit) so nothing is double-counted.
- Live-verified that scoping `-DatabaseCreated`/`-DatabaseDropped` to a specific database name
  via a WHERE predicate does **not** work - neither the collected `database_name` action (it
  reflects the connecting session's existing context, not the database being created/dropped)
  nor a direct reference to the event's own field produces a working filter; both were tried
  and both silently matched nothing. These two categories are always instance-wide by design,
  not by omission, and the function warns if `-TargetDatabase` is supplied without
  `-MetadataChanges` (the one category scoping actually works for, confirmed live: an
  unrelated database's DDL was not captured when scoped).
- `-MetadataChanges` excludes temp objects (`#...`) and SQL Server's own auto-generated
  statistics objects (`_WA_Sys_...`) by default (`-IncludeSystemGeneratedObjects` to capture
  them anyway) - both showed up as pure noise in live testing, including from dbatools' own
  connection-housekeeping temp tables.

Live-verified end to end against DEV01: idempotency (`-All` twice reports `Created` then
`Unchanged`, no session recreation), a failed login, a successful login, `CREATE DATABASE`,
scoped `CREATE`/`ALTER`/`DROP TABLE`, an out-of-scope table correctly excluded, and
`DROP DATABASE`, all correctly captured and read back via `Invoke-sqmExtendedEvents -Read`.

## [1.9.114.0] — 2026-08-30

### New: `Get-sqmErrorLog` — read and categorize the SQL Server error log with ready-made filters

Wraps dbatools' `Get-DbaErrorLog` and adds what it does not provide on its own: switches for the
event types that come up in almost every troubleshooting session instead of everyone re-inventing
the same `-match` pattern - `-FailedLogins`, `-SuccessfulLogins`, `-Logins` (both), `-Backups`,
`-Restores`, `-Errors` (internal `Error: n, Severity: n, State: n.` entries), `-Shutdowns`,
`-Startups`, `-CorruptionEvents`, `-IOErrors`, `-MemoryPressure`, `-ServiceBrokerEvents`, plus
`-Database`, `-Since`/`-Before`, `-LogNumber` (current log and/or archives), `-Top`, and a
freeform `-Pattern` that combines with any other filter or works standalone.

Login detection (`-FailedLogins`/`-SuccessfulLogins`) is language-neutral: the message templates
for 18456/18453/18454 are read from `sys.messages` on the target instance and turned into regular
expressions, the same approach `Get-sqmLoginLastAccess` already uses, so a non-English instance is
matched correctly instead of only ever finding the English wording. The remaining categories match
well-known English message text; the module does not guess localized strings it can't verify, and
`-Pattern` is the documented escape hatch for anything else or for a localized instance.

Every matched entry is returned with a `Category` label even with no filter applied, and exports
to CSV/HTML like the other reporting functions (`-OutputPath`, `-NoOpen`, `Copy-sqmToCentralPath`).

## [1.9.113.0] — 2026-08-29

### Fix: `Get-sqmDeadlockReport` silently found 0 deadlocks even when they existed

Confirmed on a machine where the (independently proven) `DeadlockCollector` T-SQL solution listed
deadlocks from `system_health` but `Get-sqmDeadlockReport` reported none. The ring-buffer query
pulled back the whole `<event>` element (`xdr.query('.')`) and PowerShell then tried to navigate to
the deadlock node via `$dlXml.event.'data'.value.'deadlock'` - if `<event>` has more than one
`<data>` child (as `xml_deadlock_report` can), `$dlXml.event.'data'` becomes an array instead of a
single element and the property chase silently returns nothing (no error, no exception - just 0
results). `DeadlockCollector` never had this problem because it extracts the `<deadlock>` node
*inside T-SQL* via a relative XQuery (`xdr.query('(data/value/deadlock)[1]')`) instead of leaving
the navigation to PowerShell's XML object model. `Get-sqmDeadlockReport` now does the same -
queries for `(data/value/deadlock)[1]` directly, so `$dl.DeadlockGraph` is already the `<deadlock>`
node and no further PowerShell-side navigation is needed.

## [1.9.112.0] — 2026-08-29

### Fix: GUI crashed picking a folder/file for `-OutputPath` or a `Files` parameter

`Show-sqmToolGui`'s Browse... buttons (OpenFileDialog/SaveFileDialog/FolderBrowserDialog) set the
textbox's `.Text` and then explicitly called `& $updatePreview` right after. `.Text` already fires
`Add_TextChanged($updatePreview)`, so `$updatePreview` was invoked twice within the same
click-handler call stack; that reentrant re-invocation of the same scriptblock (captured as a raw
.NET event handler) corrupted it, and the next `& $updatePreview` failed with "The expression after
'&' in a pipeline element produced an object that was not valid. It must result in a command name,
a script block, or a CommandInfo object." Removed the redundant explicit calls - the TextChanged
handler already covers it.

## [1.9.111.0] — 2026-08-28

### Fix: `MasterDbObjectWhitelist` default was missing `CommandLog`

Ola Hallengren's maintenance solution creates a `CommandLog` table in master by default (not just
the four stored procedures) - left off the default whitelist added in 1.9.110.0. Added, so a
standard Ola install doesn't get its own logging table flagged/dropped out of the box.

## [1.9.110.0] — 2026-08-28

### New: `Get-sqmMasterDbCustomObjects` / `Remove-sqmMasterDbCustomObjects` — clean up objects accidentally created in master

Users occasionally create tables, views, procedures, or functions directly in `master` by
accident (wrong database selected in SSMS, a script run without `USE`). Unlike a user database,
`master` has no natural owner for "this shouldn't be here."

`Get-sqmMasterDbCustomObjects` reads `sys.objects` in master for tables/views/procedures/functions
(`U`/`V`/`P`/`PC`/`FN`/`IF`/`TF`/`FS`/`FT`), excludes genuine Microsoft-shipped objects
(`is_ms_shipped`) and anything matching the new `MasterDbObjectWhitelist` module configuration
(wildcards allowed), and reports the rest as a TXT/CSV/HTML report.

`Remove-sqmMasterDbCustomObjects` drops what it finds - re-detects live per instance (not from a
possibly stale pipeline object), issues the correct `DROP TABLE`/`DROP VIEW`/`DROP PROCEDURE`/
`DROP FUNCTION` per object type, each wrapped in its own try/catch. Full `-WhatIf`/`-Confirm`
support (`ConfirmImpact = 'High'`), CSV changelog. There is no per-call bypass of the whitelist -
edit the configuration first if an object should be exempt.

New config key `MasterDbObjectWhitelist` (`Get-sqmConfig -Key 'MasterDbObjectWhitelist'` /
`Set-sqmConfig -MasterDbObjectWhitelist @(...)`), defaulting to the standard maintenance-script
family: `sp_Blitz`, `sp_BlitzBackups`, `sp_BlitzCache`, `sp_BlitzFirst`, `sp_BlitzIndex`,
`sp_BlitzLock`, `sp_BlitzWho`, `CommandExecute`, `DatabaseBackup`, `DatabaseIntegrityCheck`,
`IndexOptimize`, `sp_WhoIsActive`, `sp_BackRestRemain`.

Live-verified end to end against DEV01: created a table/view/procedure/function directly in
master, confirmed all four were detected and correctly typed, confirmed `-WhatIf` changed
nothing, confirmed targeted removal by `-ObjectName` and bulk removal both worked, confirmed a
final scan came back clean, and confirmed whitelisted names are never flagged.

## [1.9.109.0] — 2026-08-28

### Change: every per-database report now shows TRUSTWORTHY and isolation level

New shared private helper `Get-sqmDatabaseTrustIsolationMap` (`Private\Invoke-sqmHelpers.ps1`) reads
`is_trustworthy_on`, `is_read_committed_snapshot_on`, and `snapshot_isolation_state_desc` from
`sys.databases` for an entire instance in one query, and derives a single readable `IsolationLevel`
string (`READ_COMMITTED_SNAPSHOT`, `READ_COMMITTED (SNAPSHOT allowed)`, `READ_COMMITTED (default)`,
or both combined). Built as a dedicated raw-SQL query rather than trusting dbatools' `Get-DbaDatabase`
SMO object: `.Trustworthy` is reliably populated, but `.ReadCommittedSnapshot` comes back `$null` on a
standard `Get-DbaDatabase` call (SMO does not eager-load it) - confirmed live on DEV01, where a naive
`$db.ReadCommittedSnapshot` read would have silently reported every database as RCSI-off regardless of
the real setting.

Wired into every function that reports one row per database: `Get-sqmDbOwnerRisk` (new `IsolationLevel`
column, `TrustworthyOn` already existed), `Get-sqmDatabaseHealth`, `Export-sqmDatabaseDocumentation`,
`Invoke-sqmInstanceInventory`, `Invoke-sqmSetupReport`, `Export-sqmServerConfiguration` (new
`IsolationLevel`, `Trustworthy` already existed), and `Compare-sqmServerConfiguration -CompareDatabases`
(now also flags Trustworthy drift as `Critical` and isolation-level drift as `Warning` between source
and target). Live-verified end to end against DEV01's 22 databases for all seven functions.

## [1.9.108.0] — 2026-08-28

### New: `Get-sqmDbOwnerRisk` / `Repair-sqmDbOwnerRisk` — db_owner privilege-escalation audit and fix

db_owner is functionally equivalent to CONTROL on the database: members can create triggers and
procedures with `EXECUTE AS OWNER`, which run as the database owner (`dbo`), not the caller. If a
database has `TRUSTWORTHY = ON` and its owner maps to a sysadmin-privileged login (common, since
databases are usually created by an admin/setup account), any db_owner member can escalate to full
instance control via a single `CREATE PROCEDURE ... WITH EXECUTE AS OWNER`.

`Get-sqmDbOwnerRisk` finds, per database, any non-dbo db_owner members and whether that escalation
path is actually open (`TRUSTWORTHY` + sysadmin owner), and writes a TXT/CSV/HTML report - green
rows for databases with no unexpected db_owner members, red rows for the rest (Warning if just the
membership is wrong, Critical if the full escalation path is open).

`Repair-sqmDbOwnerRisk` fixes what it finds: removes the offending db_owner membership, adds
`db_datareader` + `db_datawriter`, creates a custom `db_execute` role (`CREATE ROLE ... AUTHORIZATION
dbo`) if it doesn't exist yet, grants that role `EXECUTE` on every user stored procedure in the
database (skipped if there are none), and adds the login to it. Accepts `Get-sqmDbOwnerRisk`'s
pipeline output directly. Full `-WhatIf`/`-Confirm` support (`ConfirmImpact = 'High'`), per-member
error isolation so one failing login doesn't stop the rest, and a CSV changelog per instance.

Background: [db_owner Risks: Trigger Creation, Ownership Chaining, and the Path to sysadmin](https://www.powershelldba.de/blog/articles/db-owner-privilege-escalation-risks.html)

## [1.9.107.0] — 2026-08-27

### New: `Get-sqmAlwaysOnQueueStatus` — pollable redo/send queue status, no report files

`Get-sqmAlwaysOnHealthReport` already reads redo queue / send queue per replica and database via
`sys.dm_hadr_database_replica_states`, but it always writes TXT/CSV/HTML report files on every
call - wrong shape for something called every few minutes by a poller (SQLLiveDiagnose central
poller in particular). The DMV query and threshold/status scoring (redo/send MB conversion,
`OverallStatus` OK/Warning/Critical) moved into a new private helper,
`Get-sqmAlwaysOnQueueSnapshot`, shared by both functions - `Get-sqmAlwaysOnHealthReport`'s own
behavior (AutoSeed tracking, TXT/CSV/HTML writing, thresholds) is unchanged, it just sources its
per-row data from the helper now instead of an inline query. `Get-sqmAlwaysOnQueueStatus` is the
new lightweight sibling: same `-SqlInstance/-SqlCredential/-MaxRedoQueueMB/-MaxSendQueueMB`
parameters, returns the row objects directly, no file I/O. An instance without any availability
groups returns an empty array, not an error.

## [1.9.106.0] — 2026-08-25

### Fix: `Get-sqmADGroupMembers` did not resolve real AD display names

Brought the non-recursive `Get-sqmADGroupMembers` in line with `Get-sqmADGroupMembersRecursive`,
which already resolved this correctly. Method 1 (`Get-ADGroupMember`) only returns the CN/Name
(often just the login), not the `displayName` attribute - user members now get their real
`displayName` loaded via `Get-ADUser -Properties DisplayName`. Method 2 (LDAP fallback) had a
latent bug: `sAMAccountName` and `displayName` were read via `InvokeGet` inside the same `try`,
so a group member whose AD object simply has no `displayName` attribute threw before the already-read
`sAMAccountName` was ever applied, silently falling back to the CN for both fields. Each attribute
is now read individually and tolerantly, with the same `displayName -> cn -> sAMAccountName`
fallback chain used elsewhere in the module.

## [1.9.105.0] — 2026-08-25

### New: `Unlock-sqmSqlLogin` — unlock a CHECK_POLICY-locked SQL login

Covers the two standard cases for a SQL-auth login locked out by repeated bad-password
attempts under `CHECK_POLICY = ON`: unlock without knowing/touching the current password
(known or unknown password, caller just wants back in), or a real password reset when the
password is genuinely lost. T-SQL has no standalone `ALTER LOGIN ... UNLOCK` - `UNLOCK`
only works combined with `PASSWORD =`. Without `-NewPassword` the function instead uses
the documented `CHECK_POLICY = OFF` / `= ON` toggle, which clears the Windows-managed
lockout flag without touching the password hash at all. Neither path restates
`CHECK_POLICY`/`CHECK_EXPIRATION` in the `ALTER LOGIN` statement, so SQL Server leaves
both exactly as they were; the function verifies that via `sys.sql_logins` afterward
instead of trusting "no exception = nothing changed". `-NewPassword` (SecureString) does
a real `PASSWORD = @newpwd UNLOCK` reset, passed as a query parameter and never logged;
`-MustChange` requires `CHECK_EXPIRATION = ON` on the login and fails fast with a clear
message otherwise instead of surfacing SQL Server's raw error. Already-unlocked logins are
a no-op (`Status = 'AlreadyUnlocked'`).

## [1.9.104.0] — 2026-08-24

### Discoverability: `Set-sqmSqlDirectoryPermissions` alias for `Invoke-sqmNtfsSetup`

A request to "add a function that sets permissions for SQL Server and SQL Agent on the
directories used by SQL Server" turned out to already exist as `Invoke-sqmNtfsSetup`
(auto-discovers the Engine/Agent service accounts via `Get-DbaService` and the Data/Log/
Backup/TempDB directories via `Get-DbaDefaultPath` + `sys.master_files`, backs up the ACLs
first, then grants FullControl/Modify). It just wasn't found because the `Invoke-*` verb and
"NtfsSetup" name give no hint that it's a permissions function. Added `Set-sqmSqlDirectoryPermissions`
as an alias (`Set-Alias` at the end of `Public\Invoke-sqmNtfsSetup.ps1`, registered in
`AliasesToExport`) so it surfaces under `Get-Command -Noun *Permission*` without touching the
existing function name, exports, docs, or any Agent job/script that already calls it by its
original name.

## [1.9.103.0] — 2026-08-23

### Fix: `Get-sqmWaitStatistics` silently swallowed SQL login/connection failures in the GUI

Bug report: `Show-sqmToolGui` crashed with "Cannot index into a null array" while testing
`Get-sqmWaitStatistics` against a SQL-authenticated login (`gui-launch.log`, three occurrences
within one session). Reproduced the SQL-login path headlessly (`$form.Show()` + `$btnRun.PerformClick()`
instead of `ShowDialog()`, so the Run button's real Click handler runs without blocking on a
modal dialog) with both a valid and an invalid DEV01 credential. The invalid-credential case
never threw a null-array error, but it did surface a real, separate, and reproducible bug:
`Invoke-DbaQuery @connParams -Database master -Query $waitSql -ErrorAction Stop` does not
actually throw on a failed login - dbatools just `Write-Warning`s and returns `$null` unless
`-EnableException` is passed - so the failed-login case fell through to the "instance returned
zero waits" path and the GUI showed "(No result / no output)" with no indication the login had
failed at all. Fixed by adding `-EnableException:$true` to that call, matching the pattern
already used for the connectivity-check query in `Get-sqmAlwaysOnHealthReport` /
`Get-sqmDistributedAgHealth`. Also extended `Show-sqmToolGui`'s connection-error detection
regex to recognize German SQL Server error text (e.g. "Fehler bei der Anmeldung") - the
existing patterns were English-only, so a German-locale instance's login failure fell through
to the generic `ERROR: ...` line instead of the clearer "SQL CONNECTION FAILED" message.

Could not reproduce the literal null-array crash itself despite testing successful login,
failed login (wrong password), and the default local-instance prefill combined with a
mismatched credential - none of those hit it. Hardened the two array-index sites in the
Run button's own mandatory-parameter validation (`$missing[0]` / `$paramSets[$i]`, the only
places in that handler that index by integer rather than by hashtable key) against a `$null`
array defensively, since a crash there would bypass the handler's own try/catch entirely (it
only wraps the actual command invocation, not the validation step before it) and reach the
top-level unhandled-exception handler with no script context. Also enhanced that top-level
handler in `Start-sqmToolGui.ps1` to log `$e.Exception.ErrorRecord.InvocationInfo.PositionMessage`
in addition to the bare `.StackTrace` - the interpreter-frame stack trace alone carries no file
or line number, which is why the original crash log couldn't be traced back to a cause. If this
recurs, `gui-launch.log` will now show the exact line.

## [1.9.102.0] — 2026-08-21

### GUI: Datei-/Ordnerauswahl und Ergebnis-Kopie in `Show-sqmToolGui`

Drei Verbesserungen an der Parameter-Erfassung der GUI:

1. Parameter, deren Name auf `File`/`Files` endet (z. B. `-BackupFile`/`-BackupFiles`
   bei `Invoke-sqmRestoreDatabase`), bekommen jetzt einen "Browse..."-Button, der einen
   `OpenFileDialog` oeffnet statt den Pfad von Hand eintippen zu muessen. Bei
   Array-Parametern ist Mehrfachauswahl aktiv; die gewaehlten Dateien werden genauso
   Komma-separiert in die Textbox geschrieben, wie sie das bestehende Splitting in
   `$buildCommand`/Run bereits erwartet.
2. `-OutputPath` wird jetzt mit demselben Standardverzeichnis vorbelegt, das die
   jeweilige Funktion sonst intern verwenden wuerde (`Get-sqmDefaultOutputPath`
   dahinter). Da dieser Default in praktisch allen betroffenen Funktionen ein Aufruf
   eines *privaten*, nicht exportierten Modul-Helfers ist, reicht ein einfaches
   `InvokeScript()` im GUI-Runspace nicht - der aus dem Funktions-AST extrahierte
   Default-Ausdruck wird deshalb per `$cmd.Module.NewBoundScriptBlock()` im
   Session-State des Moduls selbst ausgewertet (live an vier realen Varianten
   verifiziert: `Get-sqmWaitStatistics`, `Get-sqmAgentJobHistory`,
   `Enable-sqmMonitoringAccess`, `Install-sqmSsrsReportServer`). Der zugehoerige
   "Browse..."-Button oeffnet einen `FolderBrowserDialog` fuer Verzeichnis-Defaults,
   bzw. einen `SaveFileDialog`, wenn der Default (wie bei `Get-sqmAgentJobHistory`)
   bereits ein vollstaendiger Dateiname mit Endung ist.
3. Ueber dem Output-Feld sitzt jetzt ein "Copy output"-Button, der das Ergebnis der
   zuletzt ausgefuehrten Funktion in die Zwischenablage kopiert - bisher liess sich nur
   der Befehl selbst kopieren, nicht das Resultat.

Die neue AST-/Default-Auswertungslogik wurde gegen das echte, importierte Modul
getestet (vier Funktionen, alle vier `OutputPath`-Varianten liefern den korrekten
Pfad). Das WinForms-Layout selbst (Button-Platzierung, Zeilenbreite) liess sich in
dieser Umgebung nicht interaktiv per Klick verifizieren, da `ShowDialog()` blockiert
und kein Desktop-Screenshot-Werkzeug zur Verfuegung steht - rein per Code-Review gegen
das bestehende Layout-Muster abgesichert.

## [1.9.101.0] — 2026-08-18

### Neu: `Get-sqmBlockingHistory` + `Register-sqmBlockedProcessMonitor` - vergangene Blocking-Vorfaelle

Gemeldet: `Get-sqmBlockingReport` zeigt nur Blocking im Moment des Aufrufs, keine
zurueckliegenden Waits. Neue Funktion `Get-sqmBlockingHistory` liest dafuer
`blocked_process_report`-Events aus Extended-Events-Ring-Buffern (SPID, Login, Host,
Programm, Lock-Modus, Wait-Resource, Wartezeit, Statement-Ausschnitt je Vorfall).

**Zwei Design-Annahmen live widerlegt, bevor der finale Stand stand:**

1. Die eingebaute `system_health`-Session enthaelt `blocked_process_report` **nicht**
   zuverlaessig - auf einer Standardinstallation (DEV01) fehlt das Event komplett in der
   Session-Definition (`sys.server_event_session_events` gepruef). Ohne lauschendes Ziel
   verpuffen die Events, selbst bei aktiviertem `blocked process threshold (s)`. Neue
   Funktion `Register-sqmBlockedProcessMonitor` legt daher bei Bedarf eine eigene,
   dauerhafte Session `sqm_BlockedProcessMonitor` an (`blocked_process_report` +
   `xml_deadlock_report`, `ring_buffer`-Target, optional `-IncludeFileTarget` fuer
   laengere Aufbewahrung via `event_file`). `Get-sqmBlockingHistory` ruft das automatisch
   auf (`-SkipMonitorSetup` zum Abschalten) und liest zusaetzlich weiterhin
   `system_health` mit, falls das dort ausnahmsweise doch vorhanden ist.
2. Der Konfigurationsname ist tatsaechlich `'blocked process threshold (s)'` (mit
   Einheiten-Suffix) - `sp_configure`/`sys.configurations` kennen kein
   `'blocked process threshold'` ohne Suffix. Mit einem echten, live via zwei
   Hintergrund-Connections erzeugten Blocking-Vorfall verifiziert.
3. **Der eigentliche Auslieferungsbug:** `.value()` auf ein zuvor per `.query()`
   materialisiertes XML-Zwischenergebnis lieferte fuer jede Spalte `DBNull` - trotz
   nachweislich vollstaendiger Roh-XML. Live an einem echten, ~12 Sekunden gehaltenen
   Blocking-Vorfall auf DEV01 gefunden (`BlockedWaitMs`-Division warf
   `System.DBNull does not contain a method named 'op_Division'`). Fix: der komplette
   XPath laeuft jetzt in einem Zug direkt gegen die Ereignisspalte statt ueber eine
   Zwischenspalte - danach lieferten alle drei erzeugten Testereignisse exakt die
   erwarteten Werte (SPIDs, Wartezeiten 3.5/9.6/12.6s, Statements, Lock-Modus).
   Zusaetzlich gehaertet: `Invoke-DbaQuery` liefert SQL NULL als `[DBNull]`, nicht als
   PowerShell `$null` - reine Truthy-Pruefungen erkennen das nicht.

Alle Testartefakte (Testdatenbank, temporaere Monitor-Session, Threshold/Advanced-Options)
nach jedem Testlauf von DEV01 entfernt, Ausgangszustand wiederhergestellt.

## [1.9.100.0] — 2026-08-18

### Bugfix: `Sync-sqmBackupExcludeTable` — AG-Propagierung konnte die Primary ueberschreiben

Gemeldet: sind Aenderungen an `sqm_BackupExclude` zuverlaessig auf allen AG-Secondaries? Antwort
bis zu diesem Fix: nein, nicht ganz. Die Propagierung nutzte `sys.availability_replicas WHERE
replica_server_name <> @@SERVERNAME` - das listet nur "alle anderen Knoten", ohne Rollenbezug.
Der 30-Minuten-Sync-Job laeuft auf **allen** AG-Knoten, auch Secondaries. Feuert eine Secondary's
Zyklus zufaellig vor dem naechsten Zyklus der Primary, pusht die Secondary ihren eigenen, noch
veralteten Stand per MERGE auf die Primary - und macht damit eine gerade erst per
`Show-sqmBackupExcludeForm` gemachte Aenderung rueckgaengig, ohne dass es auffaellt. Passt zum
beobachteten Muster mehrfach hin- und her-getoggelter `IsActive`-Werte auf BLBNBGFATDBA3.

Fix: vor jeder Propagierung wird jetzt geprueft, ob die aktuelle Instanz tatsaechlich die
AG-Primary ist (`sys.dm_hadr_availability_group_states.primary_replica = @@SERVERNAME`) - exakt
dieselbe Technik wie der Primary-Fix in `Sync-sqmLoginsToAlwaysOn` (v1.8.3.0). Ist die Instanz
nicht Primary, wird die Propagierung fuer diesen Lauf komplett uebersprungen (keine Secondary
pusht mehr ungefragt ihren eigenen Stand nach aussen).

Gegen DEV01 verifiziert: neue Pruefquery laeuft fehlerfrei (liefert korrekt `IsPrimary=0` auf
dieser Nicht-AG-Instanz), `Sync-sqmBackupExcludeTable` laeuft weiterhin fehlerfrei end-to-end.
Das eigentliche Verhindern-Szenario (Secondary ueberschreibt Primary) konnte im Lab nicht in
einer echten Mehrknoten-AG nachgestellt werden - DEV01 hat kein AlwaysOn.

## [1.9.99.0] — 2026-08-18

### Architekturänderung: `New-sqmOlaUsrDbBackupJob -UseExcludeTable` — Cursor statt einer langen Ausschlussliste

Gemeldet: die bisherige Umsetzung baut eine einzige `'-DatabaseName,-DatabaseName,...'`-Liste
und haengt sie an Olas `@Databases`-Parameter an. Auf Instanzen mit vielen Ausschluessen
(Praxisfall: ~90 Zeilen in `sqm_BackupExclude`) wird diese Liste unpraktikabel lang.

Die generierte Prozedur (`sqm_Run_<Jobname>`) cursort jetzt einzeln durch jede
Kandidaten-Datenbank (aufgeloest aus `-Databases`: `USER_DATABASES`, `ALL_DATABASES` oder eine
explizite kommagetrennte Liste via `STRING_SPLIT`) und prueft pro Datenbank direkt gegen
`master.dbo.sqm_BackupExclude` (`IsActive = 0 AND IsOrphaned = 0` = uebersprungen). Nur
nicht-ausgeschlossene Datenbanken werden einzeln per `EXECUTE master.dbo.DatabaseBackup
@Databases = @dbName, ...` gesichert - es wird nie eine lange Liste zusammengebaut. Fehlt die
Tabelle (`OBJECT_ID(...) IS NULL`), wird jede Kandidaten-Datenbank gesichert.

`Show-sqmBackupExcludeForm`: die Warnzeile zur Laenge der Exclusion-Liste (Schwellwerte 1500/1900
Zeichen, RAISERROR-2047-Warnung) ist damit hinfaellig und wurde entfernt (`Update-
ExclusionLengthIndicator`, `$pWarn`-Panel).

Live gegen DEV01 verifiziert: generierte Prozedur (FULL + LOG) kompiliert und wird korrekt als
SQL-Agent-Job angelegt; isolierter Logik-Test (Stub statt echtem `DatabaseBackup`) mit einer
temporaer auf `IsActive=0` gesetzten Testdatenbank (`AdventureWorks`) bestaetigt: von 18
Kandidaten-Datenbanken wurden korrekt 17 "gesichert", die ausgeschlossene fehlt im Ergebnis.
Alle Testartefakte (Jobs, Prozeduren, Stub, Testtabelle) nach dem Test entfernt, Ausgangszustand
wiederhergestellt.

## [1.9.98.0] — 2026-08-18

### Bugfix (kritisch): `Invoke-sqmUserDatabaseBackup -UseExcludeTable` hatte die IsActive-Polaritaet invertiert

`master.dbo.sqm_BackupExclude` wird von zwei Funktionen gelesen: `New-sqmOlaUsrDbBackupJob`
(produktiver Standard, Ola-Hallengren-basiert) interpretiert `IsActive=1` korrekt als "diese
Datenbank wird gesichert" (Default fuer neu von `Sync-sqmBackupExcludeTable` erkannte
Datenbanken; seit v1.8.13.0 so verifiziert) und schliesst nur bei `IsActive=0 AND
IsOrphaned=0` aus. `Invoke-sqmUserDatabaseBackup -UseExcludeTable` filterte bislang jedoch auf
`IsActive = 1 AND IsOrphaned = 0` - also genau umgekehrt.

Praktische Folge: unter `Invoke-sqmUserDatabaseBackup -UseExcludeTable` wurde jede neu
erkannte Datenbank ab dem ersten `Sync-sqmBackupExcludeTable`-Lauf automatisch vom Backup
ausgeschlossen (Default-Wert `IsActive=1`), bis ein Admin die Checkbox in
`Show-sqmBackupExcludeForm` manuell umschaltet - ein stiller Datenverlust-Risikofall bei
gemischtem Einsatz beider Backup-Funktionen gegen dieselbe Tabelle.

Fix: Query auf `WHERE IsActive = 0 AND IsOrphaned = 0` korrigiert, Log-Meldungen und
Doku-Kommentare an die jetzt uebereinstimmende Semantik beider Funktionen angepasst. Das
GUI-Label "Aktiv (Backup)" in `Show-sqmBackupExcludeForm` war bereits korrekt und wurde nicht
veraendert.

## [1.9.97.0] — 2026-08-18

### Neu: `Get-sqmDatabaseHealth` zeigt Backup-Ausschluss (sqm_BackupExclude)

Gemeldet: eine Datenbank ohne (aktuelles) Backup im Health-Report ist im Report nicht von einer
Datenbank zu unterscheiden, die absichtlich ueber `master.dbo.sqm_BackupExclude` vom Backup
ausgenommen ist (siehe `New-sqmOlaUsrDbBackupJob` / `Invoke-sqmUserDatabaseBackup
-UseExcludeTable`). Neue Spalte "Backup-Ausschluss" im HTML-Bericht ("Ausgeschlossen (<Grund>)"
wenn gesetzt), neue Properties `ExcludedFromBackup`/`ExcludeReason` je Datenbank im
Rueckgabeobjekt/CSV, sowie eine Zusammenfassungszeile im TXT-Bericht.

Semantik: `IsActive = 0 AND IsOrphaned = 0` = ausgeschlossen (`IsActive=1` heisst "wird
gesichert", Default fuer neu erkannte Datenbanken) - deckungsgleich mit der Beschriftung "Aktiv
(Backup)" in `Show-sqmBackupExcludeForm` sowie mit `New-sqmOlaUsrDbBackupJob`. Fehlt die
Tabelle, werden keine Ausschluesse angenommen.

*Korrektur 1.9.98.0: die urspruengliche Fassung dieser Funktion (und dieses Eintrags) hatte die
Polaritaet fuer 1.9.97.0 fehlerhaft von `Invoke-sqmUserDatabaseBackup` uebernommen, dessen
Query selbst invertiert war - siehe oben.*

`OverallStatus` bleibt unveraendert - Backup-Aktualitaet fliesst schon bisher nicht in die
Bewertung ein (separate, bereits bestehende Luecke, hier nicht mit angefasst). Mit gemockten
dbatools-Daten via Pester verifiziert (3 neue Tests: Flag+Grund gesetzt, unbeteiligte DB bleibt
unmarkiert, HTML enthaelt Spalte+Text).

## [1.9.96.0] — 2026-08-18

### Neu: `Get-sqmDatabaseSpaceReport` - Fuellstand der Datenbankdateien (Data + Log)

Bisher gab es keinen Report fuer den tatsaechlichen Fuellstand einer Datenbank (belegte Datenseiten
vs. allokierte Dateigroesse) - nur benachbarte, aber andere Kennzahlen: `Get-sqmDiskSpaceReport`
(freier Platz auf dem Windows-Laufwerk) und `Get-sqmAutoGrowthReport` (allokierte Dateigroesse +
Autogrowth-Konfiguration). Neue Funktion liest pro Datenbank Data- und Log-Dateien getrennt aus,
aggregiert je Datenbank zu einem Fuellstand in % und markiert `Warning`/`Critical` ab konfigurierbaren
Schwellwerten (`-WarnThresholdPct` 80 / `-CriticalThresholdPct` 90, Default). CSV (Datei-Detail) +
HTML (Datenbank-Zusammenfassung, farbcodiert) im etablierten Report-Format, Default-`-OutputPath`
nach demselben Muster wie die uebrigen Reports (`Get-sqmDefaultOutputPath` + `DatabaseSpaceReport`).

Aufbauend auf dbatools' `Get-DbaDbSpace`. Fallstrick beim Bau entdeckt: `Get-DbaDbSpace`s eigener
`-IncludeSystemDBs`-Switch ist in der hier installierten dbatools-Version (2.8.4) deprecated und
bricht mit `Stop-Function` ab, ohne etwas zurueckzugeben - `-IncludeSystemDatabases` steuert die
System-DB-Aufnahme deshalb ueber `-ExcludeDatabase` (master/model/msdb/tempdb), nicht ueber den
kaputten Switch. Mit gemockten dbatools-Daten via Pester verifiziert (8 Tests: Schwellwert-Logik,
Critical-/OK-Einstufung, CSV/HTML-Erzeugung inkl. Default-Pfad).

## [1.9.95.0] — 2026-08-18

### Fix: sechs weitere Funktionen ohne Default-Wert fuer `-OutputPath`

Vollstaendige Durchsicht aller oeffentlichen Funktionen mit `-OutputPath`-Parameter nach den
Einzelfixes fuer `Get-sqmBlockingReport` (v1.9.93.0) und `Get-sqmDeadlockReport` (v1.9.94.0): 23
Funktionen hatten einen unbedingten `[string]$OutputPath,`-Parameter ohne Default. 17 davon waren
bereits korrekt (Default schon im `begin`-Block gesetzt, z. B. `Invoke-sqmPerfBaseline`,
`Get-sqmCertificateReport`, `Invoke-sqmRestoreTest`) oder haben `-OutputPath` bewusst anders belegt
(`Export-sqmDatabaseSettings`/`Export-sqmDatabaseLogins`: Mandatory, da Kennwort-Hashes/Settings
ohne explizites Ziel nicht exportiert werden sollen; `Set-sqmConfig`: setzt den Konfigurationswert
selbst, kein Report-Pfad). Sechs Funktionen fehlte der Default tatsaechlich - Fix nach dem
etablierten Muster `(Join-Path (Get-sqmDefaultOutputPath) '<Unterordner>')`:
- `Get-sqmLoginLastAccess` → `...\LoginLastAccess`
- `Get-sqmLoginPermissions` → `...\LoginPermissions`
- `Get-sqmTempDbRecommendation` → `...\TempDbRecommendation`
- `Get-sqmIndexFragmentation` → `...\IndexFragmentation`
- `Invoke-sqmPatchAnalysis` → `...\PatchAnalysis`
- `Get-sqmAgentJobHistory` → Sonderfall: `-OutputPath` ist dort ein kompletter Dateipfad (nicht
  Verzeichnis), Default ist deshalb ein vollstaendiger, zeitgestempelter Dateiname unter
  `...\AgentJobHistory`; Schreiblogik legt das uebergeordnete Verzeichnis jetzt bei Bedarf an.

Alle sechs mit gemockten dbatools-Daten via Pester verifiziert: CSV/HTML landen jetzt ohne
explizites `-OutputPath` im Default-Ordner.

## [1.9.94.0] — 2026-08-18

### Fix: `Get-sqmDeadlockReport` hatte keinen Default-Wert fuer `-OutputPath`

Gleicher Fehler wie eben bei `Get-sqmBlockingReport` (siehe dort): ohne explizites `-OutputPath`
wurden nie XDL-Graphen oder ein HTML-Summary geschrieben. Fix nach demselben Muster
`(Join-Path (Get-sqmDefaultOutputPath) 'DeadlockReport')`. Anmerkung: mindestens 23 weitere
oeffentliche Funktionen haben denselben unbedingten `[string]$OutputPath,`-Parameter ohne
Default - noch nicht angefasst, da nicht angefragt.

## [1.9.93.0] — 2026-08-18

### Fix: `Get-sqmBlockingReport` hatte keinen Default-Wert fuer `-OutputPath`

Wie schon bei den fuenf Batch-B3-Funktionen in v1.9.80.0 (siehe dort) fehlte `-OutputPath` ein
Standardwert - ohne explizite Angabe wurde nie ein CSV/HTML-Report geschrieben. Fix nach dem
etablierten Muster `(Join-Path (Get-sqmDefaultOutputPath) 'BlockingReport')`. Die bestehende
Bedingung `-and $blockedSessions.Count -gt 0` bleibt unveraendert (analog `Get-sqmMissingIndexes`:
bewusst kein leerer Report, wenn keine Blockierung vorliegt).

## [1.9.92.0] — 2026-08-17

### Neu: `Invoke-sqmSplunkConfiguration` - Modus `Remove` zum Rueckbau der Splunk-Konfiguration

Bisher konnte die Funktion die Splunk-Konfiguration nur einrichten (`Set`) oder pruefen (`Test`),
aber nicht wieder entfernen. Neuer Modus `Remove`: loescht alle `MSSQLn_Log`-Umgebungsvariablen
(unabhaengig von noch vorhandenen SQL-Instanzen, da beim Ausbau/Deinstallieren einer Instanz die
Registry-Eintraege bereits weg sein koennen) und stoppt den `SplunkForwarder`-Dienst. Funktioniert
lokal sowie ueber die bestehenden `-Remote`/`-ComputerList`-Wege, da die interne Kernlogik jetzt
den Modus als String statt als Set/Test-Bool durchreicht.

### Fix: `Invoke-sqmSplunkConfiguration` - fehlende Administratorrechte wurden als `Success` gemeldet

`_sqmSplunk_LocalCore` bricht bei fehlenden Administratorrechten (Modus `Set`/`Remove`) fruehzeitig
ab, aber der oeffentliche Rueckgabewert wurde davon unabhaengig nur anhand des tatsaechlichen
Ist-Zustands (vorhandene Env-Vars/Dienststatus) gebildet - dadurch meldete die Funktion faelschlich
`Status = Success` bzw. `NotConfigured`, obwohl gar nichts ausgefuehrt wurde. `_sqmSplunk_LocalCore`
gibt jetzt `$true`/`$false` zurueck; ein `$false` fuehrt lokal zu `Status = Error` mit der
eigentlichen Fehlermeldung. Im Remote-/List-Pfad wird der Rueckgabewert jetzt abgefangen (statt
unterhalb in `$results` einzusickern) und markiert den betroffenen Zielrechner als
`Fehler (siehe Zielrechner-Log)`.

## [1.9.91.0] — 2026-08-17

### Fix: Stop-sqmSqlProcess - Benachrichtigungstext nannte nur die Session, nicht die Konsequenz

Der `-NotifyOwner`-Nachrichtentext benannte SPID/Datenbank/Instanz und dass die Session "beendet"
wurde, sagte dem Empfaenger aber nicht, was das konkret fuer ihn bedeutet: Verbindung geschlossen,
laufende Transaktion automatisch zurueckgerollt, ggf. erneut anmelden. Aus einem Livetest gegen
DEV01 als zu wenig aussagekraeftig zurueckgemeldet. Text erweitert, damit die Konsequenz explizit
benannt wird statt nur der beendete Zustand.

## [1.9.90.0] — 2026-08-17

### Neu: `Stop-sqmSqlProcess` - SQL-Session beenden mit optionaler Besitzerbenachrichtigung

Bisher gab es in sqmSQLTool keine eigene Funktion zum gezielten Beenden einzelner SQL-Sessions
(nur den internen KILL-Aufruf in `Invoke-sqmRestoreDatabase` fuer Restore-Retries).
`Stop-sqmSqlProcess` liest vor dem Kill Login/Hostname/Programm/Datenbank der Ziel-SPID(s) aus
`sys.dm_exec_sessions`, beendet sie per `Stop-DbaProcess` und sendet bei `-NotifyOwner`
anschliessend eine Nachricht per `msg.exe` an den Hostnamen der Session ("net send" existiert
seit Vista nicht mehr). `-NotifyOwner` ist standardmaessig AUS, damit automatisierte/Job-Kills
keine Popups ausloesen. Ein Fehlschlag der Benachrichtigung (Host offline, keine Rechte, kein
Hostname bekannt) bricht den bereits erfolgten Kill nicht ab, sondern wird nur als eigenes
`NotifyStatus`-Feld im Ergebnis protokolliert. Unterstuetzt Mehrfach-SPIDs in einem Aufruf (z.B.
direkt aus `Get-sqmBlockingReport` gespeist) sowie `-WhatIf`/`-Confirm` (ConfirmImpact = High).
msg.exe-Zustellung selbst wurde noch nicht live gegen die Workgroup-Laborumgebung verifiziert -
host_name ist ein vom Client gemeldeter, nicht verifizierter Wert und bei Verbindungen ueber
Anwendungsserver/Service-Accounts sitzt dort haeufig niemand Interaktives.

## [1.9.89.0] — 2026-08-15

### Fix: Show-sqmToolGui - Mehrfachwerte bei Array-Parametern (z.B. -Database) gingen verloren

Array-Parameter wie `[string[]]$Database` (z.B. bei `Invoke-sqmUserDatabaseBackup`) wurden in der
GUI als normale einzeilige Textbox dargestellt. Beim Klick auf "Run" wurde der eingegebene Text
unveraendert als EIN String an den Parameter uebergeben (`$params[$pname] = $ctrl.Text`). Gab der
Anwender z.B. "DB1, DB2" ein, band PowerShell diesen String als Array mit genau EINEM Element
("DB1, DB2") an den Parameter, statt zwei getrennte Datenbanknamen zu liefern. Die Folge:
`Invoke-sqmUserDatabaseBackup` fand keine passende Datenbank und meldete "Keine Benutzerdatenbanken
fuer Backup gefunden", obwohl beide Datenbanken existierten. Behoben, indem der Run-Handler und die
Kommandovorschau (Copy to clipboard) den Textbox-Inhalt bei Array-Parametern jetzt an Komma/Semikolon
splitten und ein echtes Array binden; das Parameter-Tooltip weist bei Array-Typen zusaetzlich auf die
Komma-Trennung hin. Live gegen DEV01 verifiziert (vorher: "NotFound"/"NoDatabasesFound" bei
kommagetrennter Eingabe, danach: beide Datenbanken korrekt aufgeloest).

## [1.9.88.0] — 2026-08-14

### Neu: `Import-sqmServerConfiguration` - Counterpart zu `Export-sqmServerConfiguration`

Der Export erzeugte bisher nur Snapshots (fuer Dokumentation/Vergleich/Rollback), es gab keinen Weg
sie wieder anzuwenden. `Import-sqmServerConfiguration` liest eine per Export-sqmServerConfiguration
geschriebene JSON-Datei und wendet davon alles an, was auf einer bereits installierten Instanz
tatsaechlich restaurierbar ist: sp_configure (per `Set-DbaSpConfigure`), BackupDirectory/DefaultFile/
DefaultLog (per `Set-DbaDefaultPath`), TempDb-Dateigroessen/-Growth (per `ALTER DATABASE tempdb
MODIFY FILE`, verkleinert nie) und Dienst-StartMode. Aktueller und Zielwert werden vorher verglichen,
sodass nur tatsaechliche Abweichungen angefasst werden - jede Einstellung bekommt eine eigene
Ergebniszeile (Success/Skipped/Failed/WhatIf), analog zu `Import-sqmDatabaseLogins`. Nicht
restaurierbare Kategorien (Edition/Collation/LoginMode als reine Serverinstallations-Eigenschaften,
DatabaseMail, LinkedServers, das Databases-Inventar) werden als 'Informational' ausgewiesen statt
stillschweigend ignoriert.

### Neu: `Export-sqmDatabaseSettings` / `Import-sqmDatabaseSettings` - Datenbank-Options (SSMS "Options"-Seite)

Ergaenzt die bereits vorhandenen Server-weiten Snapshots um die Datenbank-Ebene: erfasst bzw.
restauriert die komplette Options-Seite der SSMS Database Properties (Compatibility Level, Recovery
Model, Page Verify, Target Recovery Time, Delayed Durability, alle ANSI-/ARITHABORT-/AUTO_*-Flags,
Cursor-Default, Parameterization, DB Chaining, Trustworthy, sowie - nur mit
`-IncludeExclusiveOptions`, da sie aktive Verbindungen trennen koennen - ReadOnly,
ReadCommittedSnapshot und BrokerEnabled). Beide Funktionen teilen sich die Settings-Definition
(`Get-sqmDatabaseSettingsDefinition` in Private/), damit Export und Import nie auseinanderlaufen.
`Export-sqmDatabaseSettings` liest alle Datenbanken in einer einzigen Abfrage gegen sys.databases
(kein Connect je Datenbank noetig), `Import-sqmDatabaseSettings` vergleicht vor jeder Aenderung den
Live-Wert und wendet ausschliesslich Abweichungen per `ALTER DATABASE ... SET` an - eine
Ergebniszeile pro Einstellung und Datenbank.

### Neu: HTML-Bericht bei `Export-sqmServerConfiguration` und `Export-sqmDatabaseSettings`

Beide Export-Funktionen schreiben jetzt zusaetzlich zur JSON-Snapshot-Datei einen HTML-Bericht mit
gleichem Dateinamen (.html statt .json) im sqmSQLTool-Theme (`ConvertTo-sqmHtmlReport`), gedacht zum
direkten Zeigen beim Kunden statt der rohen JSON-Datei. `Export-sqmServerConfiguration` listet
sp_configure, Instance Properties, Services, TempDb-Dateien, Database-Mail-Profile und Linked
Servers tabellarisch auf; `Export-sqmDatabaseSettings` zeigt eine Uebersichtstabelle aller
Datenbanken plus je Datenbank ein aufklappbares Detail (`<details>`) mit allen erfassten
Options-Werten. Wird wie bei den uebrigen Report-Funktionen des Moduls automatisch geoeffnet, `-NoOpen`
unterdrueckt das; der Pfad kommt als neues `ReportPath`-Feld im Rueckgabeobjekt.

### Fix: `Export-sqmServerConfiguration` erfasste praktisch keine sp_configure-Werte

`$server.Configuration` ist selbst kein Enumerable (ein `foreach` darueber liefert nur ein einzelnes
leeres SMO-Objekt) - die eigentlichen ~95 sp_configure-Eintraege liegen unter
`$server.Configuration.Properties`. Live gegen DEV01 getestet: vor dem Fix enthielt der Snapshot nur
einen leeren SpConfigure-Eintrag, `ConfigName` war ausserdem auf dieser SMO-Version durchgehend leer
(jetzt Fallback auf `DisplayName`, das Set-DbaSpConfigure -Name ebenfalls akzeptiert). Ohne diesen Fix
haette `Import-sqmServerConfiguration` nie etwas zum Anwenden gehabt. Betrifft nur die
SpConfigure-Erfassung, alle anderen Kategorien waren bereits korrekt.

## [1.9.87.0] — 2026-08-14

### Erweitert: `Get-sqmAutoGrowthReport` - TXT/HTML-Bericht ergaenzt

Bisher gab `Get-sqmAutoGrowthReport` nur das Objekt-Array zurueck, ohne Berichtsdateien
zu schreiben (anders als die uebrigen Report-Funktionen im Modul). Jetzt werden - wie bei
`Get-sqmDiskSpaceReport` - zusaetzlich ein TXT- und ein HTML-Bericht (nach Status sortiert,
farbcodiert) in `-OutputPath` abgelegt (Default: `AutoGrowthReports`-Unterordner unter dem
konfigurierten Standard-Ausgabepfad) und per `Invoke-sqmOpenReport` geoeffnet (`-NoOpen`
unterdrueckt das).

Die Funktion wird auch intern von `Get-sqmFileGrowthHistory` als reine Datenquelle
aufgerufen; damit dort nicht bei jedem Lauf zusaetzlich ein eigener AutoGrowth-Bericht
entsteht, ruft `Get-sqmFileGrowthHistory` jetzt mit dem neuen Schalter `-NoReport` auf.
Das zurueckgegebene Objekt-Array selbst ist unveraendert (bestehende Aufrufer funktionieren
unveraendert weiter).

## [1.9.86.0] — 2026-08-13

### Neu: `Get-sqmFileGrowthHistory` - Datei-Wachstum ueber die Zeit aufzeichnen und prognostizieren

`Get-sqmAutoGrowthReport` liefert nur eine Momentaufnahme der AutoGrowth-Konfiguration
(aktuelle Groesse, Growth-Typ/-Wert, MaxSize) - keine Historie und keinen Trend.

`Get-sqmFileGrowthHistory` schliesst diese Luecke nach dem gleichen Muster (Methode B1)
wie `Get-sqmDiskSpaceReport`: Bei jedem Lauf wird `Get-sqmAutoGrowthReport -Detailed` als
alleinige Datenquelle abgefragt und die aktuelle Groesse jeder Datei in eine
Snapshot-Historie pro Instanz (`FileGrowthHistory_<Instanz>.json`) angehaengt. Eine
lineare Regression ueber das `-HistoryDays`-Fenster liefert MB/Tag Wachstum je Datei und,
bei begrenzter MaxSize, die Prognose in wie vielen Tagen die Grenze erreicht wird. Die
Regressions-/Konfidenzberechnung selbst wird nicht neu geschrieben, sondern die bereits
vorhandene modulinterne Hilfsfunktion `Get-sqmVolumeForecast` (aus `Get-sqmDiskSpaceReport.ps1`,
generisch fuer beliebige Timestamp/Groesse-Zeitreihen) wiederverwendet. Ergebnis wird wie
gewohnt als TXT/CSV/HTML-Bericht abgelegt.

Braucht mindestens `-MinDataPoints` (Default 5) wiederkehrende Laeufe (z. B. taeglicher
Agent-Job) bevor eine Prognose statt "sammelt noch" ausgegeben wird.

Funktionsanzahl im Modul: 164 -> 165.

## [1.9.85.0] — 2026-08-12

### Neu: `Restore-sqmSysadminAccess` - Notfall-Wiederherstellung bei komplettem DBA-Lockout

Bislang gab es im Modul keine Funktion fuer den Fall, dass auf einer Instanz KEIN
funktionierender sysadmin-Login mehr existiert (Logins geloescht, Passwoerter verloren,
versehentlich alle sysadmin-Mitgliedschaften entzogen). Bisher blieb dafuer nur die
manuelle Prozedur: Dienst stoppen, mit Startparameter `-m"..."` (Single-User-Mode) neu
starten, per `sqlcmd` als lokaler Administrator verbinden (im Single-User-Mode implizit
sysadmin), Login anlegen/Passwort zuruecksetzen, `sp_addrolemember`/`ALTER SERVER ROLE`,
Dienst wieder normal starten.

`Restore-sqmSysadminAccess` automatisiert genau das (dbatools
`Stop-DbaService`/`Set-DbaStartupParameter -SingleUser`/`Start-DbaService`), fuehrt
Login-Anlage/-Reset + Rollenvergabe + Trigger-Deaktivierung/-Reaktivierung dabei in
EINEM einzigen T-SQL-Batch/EINER einzigen Verbindung aus (Single-User-Mode erlaubt nur
genau eine Verbindung - jeder zusaetzliche Roundtrip waere ein Zeitfenster fuer einen
konkurrierenden Verbindungsversuch) und baut den Single-User-Mode im `finally`-Block in
JEDEM Fall wieder zurueck, auch nach einem Fehler mitten in der Prozedur. Generiertes
Passwort wird nur im Rueckgabeobjekt ausgegeben, nie geloggt.

ConfirmImpact bleibt bewusst 'High' MIT aktivem interaktivem Rueckfrage-Dialog (anders
als z.B. `Grant-sqmTemporarySysadmin`) - gedacht als manuelle Notfallmassnahme am
Keyboard, nicht fuer unbeaufsichtigte Automation.

Funktionsanzahl im Modul: 163 -> 164.

## [1.9.84.0] — 2026-08-12

### Neu: `Get-sqmDatabaseRestoreHistory` - letzter Restore-Zeitpunkt je Datenbank

Bislang gab es im Modul keine Funktion, die auflistet, wann eine Datenbank zuletzt restauriert
wurde - relevant fuer Compliance-Nachweise, Migrations-/Test-Nachverfolgung und um zu erkennen,
ob eine erwartete Restore-Prozedur tatsaechlich gelaufen ist.

`Get-sqmDatabaseRestoreHistory` listet fuer jede Datenbank auf der Instanz (gleiche
Filterung wie `Get-sqmDatabaseHealth`: exkl. tempdb, System-DBs standardmaessig ausgeschlossen,
`-ExcludeDatabase`-Wildcards) den letzten Restore-Vorgang aus `msdb.dbo.restorehistory` (via
dbatools `Get-DbaDbRestoreHistory -Last`): Zeitpunkt, Typ (Database/Log/Differential/...),
durchfuehrender Login und Quelldatei. Datenbanken ohne jede Restore-Historie - der Normalfall bei
den meisten Produktivdatenbanken - werden explizit als "(nie restauriert)" ausgewiesen statt
stillschweigend aus der Liste zu fehlen (reines `Get-DbaDbRestoreHistory` liefert nur Zeilen fuer
tatsaechlich restaurierte Datenbanken).

Berichte werden wie bei den uebrigen `Get-sqm*`-Reportfunktionen als CSV/TXT/HTML unter
`-OutputPath` abgelegt (Default: `<OutputPath config>\DatabaseRestoreHistory`).

Unit-Tests (Pester, gemockt dbatools): 10/10 gruen. Gesamte Modul-Testsuite (229 Tests) gruen.
Funktionsanzahl im Modul: 162 -> 163 (README aktualisiert).

## [1.9.83.0] — 2026-08-12

### Fix: `Invoke-sqmRestoreDatabase` scheiterte trotz erfolgreichem SetSingleUser mit "Exclusive access could not be obtained"

Gemeldet anhand eines echten Laufs (SQL01, Restore von `SalesDB` aus
`F:\Transfer\SalesDB.bak`): `SetSingleUser` protokollierte Erfolg, der direkt
anschliessende `Restore-DbaDatabase`-Aufruf scheiterte trotzdem mit "Exclusive access could not
be obtained because the database is in use."

Ursache: `ALTER DATABASE ... SET SINGLE_USER WITH ROLLBACK IMMEDIATE` lief ueber
`Invoke-DbaQuery`, dessen Verbindung danach geschlossen wird - der einzige Verbindungs-Slot war
damit wieder frei. Bis `Restore-DbaDatabase` seine eigene, neue Verbindung aufbaute (dazwischen
liegt zusaetzlich noch `RESTORE FILELISTONLY` fuer das Auto-FileMapping), konnte sich eine fremde
Session neu verbinden und den Slot belegen - der eigentliche RESTORE-Befehl fand die Datenbank
dann wieder "in use" vor.

Fix: Der Restore-Schritt erkennt genau diese Fehlermeldung jetzt und beendet alle Sessions auf der
Zieldatenbank per `Stop-DbaProcess`, bevor er es erneut versucht (bis zu 3 Versuche). Ein erneutes
`ALTER DATABASE SET SINGLE_USER` haette hier NICHT geholfen - dieser Befehl braucht selbst
exklusiven Zugriff, der ja gerade durch die fremde Session blockiert ist (Henne-Ei-Problem);
`Stop-DbaProcess` wirkt dagegen unabhaengig vom aktuellen User-Access-Modus.

Beim Schreiben der Regressionstests dafuer zusaetzlich einen unabhaengigen, vorbestehenden Bug
gefunden und mitbehoben: `-DatabaseName` hatte neben dem an das `FromHistory`-Set gebundenen
Attribut ein zweites, unbenanntes `[Parameter(Mandatory = $false)]` (== `__AllParameterSets`).
Kombiniert mit den explizit benannten Sets `SingleFile`/`Sequence` (ueber `-BackupFile`/
`-BackupFiles`) konnte PowerShell den Parametersatz nicht mehr auflösen, sobald `-BackupFile`
UND `-DatabaseName` gemeinsam angegeben wurden - exakt der in `.EXAMPLE` dokumentierte
Standardfall. Der Aufruf scheiterte dadurch bereits beim Parameter-Binding mit
"Parameter set cannot be resolved", bevor auch nur eine Zeile der Funktion lief. Ein bestehender
Unit-Test hatte das unbemerkt ueberdeckt, weil er nur pauschal `Should -Throw` ohne
Meldungsabgleich pruefte - die eigentlich getestete Ursache (`Get-sqmDatabaseAgMembership`
schlaegt fehl) wurde dadurch nie erreicht. Fix: `$DatabaseName` bekommt jetzt fuer jedes Set ein
eigenes, explizit benanntes `[Parameter(...)]`-Attribut statt der unbenannten Variante.

Unit-Tests (Pester, gemockt): 17/17 gruen inkl. zweier neuer Regressionstests fuer den
Exclusive-Access-Retry (erfolgreicher Retry nach 2 Fehlversuchen, endgueltiger Abbruch nach 3
Versuchen ohne Endlos-Retry) sowie einem verschaerften Test fuer den Parameterset-Fix. Gesamte
Modul-Testsuite (219 Tests) weiterhin gruen.

## [1.9.82.0] — 2026-08-11

### Fix: `Invoke-sqmSplunkConfiguration` schrieb im Remote-/List-Modus kein Controller-Log

Gemeldet: "Ebenso soll ein Log als Standardverhalten geschrieben werden." Im Local-Modus schrieb
`_sqmSplunk_LocalCore` bereits immer ein vollstaendiges Log. Im Remote- (AD-OU) und List-Modus
ging jede Meldung des Controllers (AD-Suche, Verbindungsversuche pro Zielrechner, Abschluss-
Zusammenfassung) nur an `Write-Host`/GUI-Callback - ohne Log-Datei auf dem Rechner, von dem aus
der Befehl gestartet wurde. Nur die Zielrechner selbst schrieben (via `Invoke-Command`) ihr
eigenes lokales Log.

Fix: `_sqmSplunkGuiLog` schreibt jetzt immer zusaetzlich in eine Log-Datei, wenn eine angegeben
ist (Protokollierung ist Standardverhalten, kein Opt-in-Parameter noetig). Ein Log-Dateipfad wird
zentral einmal pro Aufruf berechnet und durchgereicht (`_sqmSplunk_ForOU` → `_sqmSplunk_ForList` →
`_sqmSplunk_OnComputers`), inklusive der Abschluss-Tabelle. `_sqmSplunk_LocalCore` nimmt jetzt
direkt einen fertigen Dateipfad entgegen statt selbst einen zu erzeugen - Zielrechner im
Remote-/List-Modus erzeugen ihren eigenen Dateinamen weiterhin selbst (auf sich selbst, getrennt
vom Controller-Log).

Live verifiziert (powershell.exe 5.1, DEV03): Local-, List- (inkl. nicht erreichbarem Host und
leerer Liste) und Remote-Modus erzeugen jeweils genau eine Log-Datei mit vollstaendigem
Nachrichtenverlauf; die zuvor behobene `AmbiguousParameterSet`-Regression (siehe [1.9.81.0])
bleibt bestehen.

## [1.9.81.0] — 2026-08-11

### Fix: `Invoke-sqmSplunkConfiguration` wirft ParameterBindingException beim Setzen von `-Remote` oder `-SearchOU`

Gemeldet: "Error beim ParameterBinding" beim Setzen von Remote oder SearchOU. Live nachgestellt
(powershell.exe 5.1): Sobald `-ComputerList` zusammen mit `-Remote`/`-SearchOU` gebunden wird -
auch mit leerem Array, `$null` oder `Remote:$false` reicht bereits die reine Angabe des Parameters -
wirft PowerShell `AmbiguousParameterSet` ("Der Parametersatz kann mit den angegebenen benannten
Parametern nicht aufgeloest werden."), noch bevor der Funktionsrumpf laeuft.

Ursache: Die `param()`-Deklaration hatte `Remote`/`SearchOU` und `ComputerList` ueber
`ParameterSetName` als hart gegenseitig exklusiv markiert - obwohl der Funktionsrumpf selbst
bereits eine Prioritaetskette dafuer implementiert (`if ($Remote) ... elseif ($ComputerList) ...
else`). Diese Rumpf-Logik war durch die strikte Set-Pruefung nie erreichbar, sobald beide Parameter
gleichzeitig gebunden wurden - z. B. wenn im GUI-Formular sowohl `SearchOU` befuellt als auch aus
einem vorherigen Versuch noch Text in `ComputerList` steht.

Fix: `ParameterSetName`-Attribute von `Remote`, `SearchOU`, `ComputerList` und `Credential`
entfernt. Die Funktion hat jetzt nur noch einen Parametersatz; welcher Ausfuehrungspfad
(Remote/List/Local) genutzt wird, entscheidet weiterhin die bereits vorhandene Prioritaetslogik im
Rumpf. Live verifiziert (powershell.exe 5.1, DEV03): alle zuvor fehlschlagenden Kombinationen
(`SearchOU` + leeres/`$null`/gesetztes `ComputerList`, `Remote:$false` + `SearchOU`, `Remote:$true`
+ leeres `ComputerList`) binden jetzt fehlerfrei und laufen im jeweils korrekten Zweig.

## [1.9.80.0] — 2026-08-10

### Fix: `Get-sqmWaitStatistics` und fünf Batch-B3-Geschwister schreiben jetzt auch ohne `-OutputPath` einen Report

Gemeldet: "Get-sqmWaitStatistics erstellt keinen HTML-Report mehr". Live-Test gegen DEV01 mit
sowohl dem aktuellen Source-Stand als auch der auf einem Testrechner installierten Version
(v1.9.51.0) zeigte in beiden Staenden korrekten, funktionierenden CSV+HTML-Code - kein
Regressions-Bug. Ursache war Aufruf ohne `-OutputPath`: Anders als z. B. `Get-sqmDiskSpaceReport`
oder `Get-sqmLoginSettings` hatte `Get-sqmWaitStatistics` (und mit ihr vier weitere Funktionen aus
dem selben "Report-Standardisierung Batch B3", die im Juni zusammen die HTML-Ausgabe erhielten)
keinen Default-Wert fuer `-OutputPath` - ohne den Parameter wurde nie eine Datei geschrieben, auch
keine CSV, nur Objekte/Log.

Fix (Default-Wert nach dem bereits etablierten Muster `(Join-Path (Get-sqmDefaultOutputPath)
'<Unterordner>')`, wie es `Get-sqmLoginSettings`/`Get-sqmDiskSpaceReport` bereits nutzen):
- `Get-sqmWaitStatistics` → `...\WaitStatistics`
- `Get-sqmPerfCounters` → `...\PerfCounters`
- `Get-sqmConnectionStats` → `...\ConnectionStats`
- `Get-sqmMissingIndexes` → `...\MissingIndexes`
- `Get-sqmLongRunningQueries` → `...\LongRunningQueries`

`Get-sqmLoginSettings` hatte bereits einen Default und war nicht betroffen.

Live gegen DEV01 verifiziert (frischer Modul-Reimport aus dem Source-Verzeichnis, nicht die
lokal installierte Kopie - siehe Hinweis in [[feedback_sqmsqltool_installed_vs_source]]):
`Get-sqmWaitStatistics`, `Get-sqmConnectionStats` und `Get-sqmPerfCounters` schreiben jetzt ohne
`-OutputPath` automatisch CSV+HTML in den Default-Ordner. `Get-sqmMissingIndexes` schreibt bei 0
Treffern weiterhin bewusst keine Datei (eigene, unveraenderte Bedingung `-and $results.Count -gt
0`) - kein Bug, sondern vermeidet leere Reports.

## [1.9.79.0] — 2026-08-10

### Feature: `New-sqmAgentCommandJob` — beliebige sqmSQLTool-Funktionen generisch als Agent-Job-Step

Hintergrund: Die bisherigen `New-sqm*Job`-Funktionen (`New-sqmRestoreDatabaseJob`,
`New-sqmAlwaysOnRepairJob`, ...) sind jeweils fest auf EINE Zielfunktion mit fest verdrahteten
Parametern zugeschnitten - jede baut ihre eigene Argument-String-Zeile per Hand. Fuer beliebige
sqmSQLTool-Funktionen mit unterschiedlichsten Parametersaetzen skaliert das nicht; ein frueherer
generischer Versuch (`Private\New-sqmCmdExecJobStep.ps1` / `_CreateCmdExecJobStep`) baute
Parameter per doppelt-quotierter String-Interpolation in den generierten Wrapper ein und brach bei
`$`-Zeichen in Pfaden sowie durch hartkodierte, nicht auf jede Funktion zutreffende Flags
(`-Verbose -ContinueOnError`) - wird seither von den produktiven Job-Funktionen nicht mehr
verwendet (siehe deren Kommentare zu `_q`-Escaping).

`New-sqmAgentCommandJob` loest das strukturell statt durch besseres Escaping: Parameter werden nie
als Text in generierten PowerShell-Quellcode eingebettet, sondern per `Export-Clixml` typisiert in
eine Datei pro Step geschrieben. Ein einziger, wiederverwendbarer Wrapper (`generic-invoke.ps1`,
unter `...\sqmSQLTool\jobs\`) laedt die Datei per `Import-Clixml` und ruft die per `-FunctionName`
uebergebene Zielfunktion per Splatting auf - dieselbe Wrapper-Datei bedient jede beliebige
sqmSQLTool-Funktion, ohne pro Funktion neuen Code zu generieren. `-EnableException`/`-Confirm:$false`
werden nur gesetzt, wenn `Get-Command` bestaetigt, dass die Zielfunktion den Parameter ueberhaupt
kennt - der Bug mit den hartkodierten Flags aus dem alten Ansatz kann so nicht mehr auftreten.
`Get-Command -Module sqmSQLTool` wirkt zusaetzlich als Allowlist (nur exportierte Funktionen sind
aufrufbar) und faengt Tippfehler im Funktionsnamen schon vor dem Anlegen ab.

Zwei Achsen sind unabhaengig waehlbar:
- **Ein Job/mehrere Steps**: `-Command` nimmt ein Array von Hashtables (`FunctionName`,
  `Parameters`, optional `StepName`) - jeder Eintrag wird ein eigener, per `GoToNextStep`
  verketteter CmdExec-Step; jeder Step beendet den Job bei Fehler sofort (`QuitWithFailure`,
  Fail-Fast). `-AppendStep` haengt spaeter weitere Steps an einen bestehenden Job an; dabei wird
  der bisher letzte Step automatisch von `QuitWithSuccess` auf `GoToNextStep` umgestellt (per
  `Set-DbaAgentJobStep -StepName` - dieses Cmdlet hat kein `-StepId`, siehe Fix in [1.7.x] weiter
  unten), sonst wuerden die neuen Steps nie erreicht.
- **On-Demand/Scheduled**: `-ScheduleType None` (Default) vs. `Daily`/`Weekly`/`Monthly` via
  `New-DbaAgentSchedule` (gleiches Muster wie `New-sqmRestoreTestJob`), plus `-StartJob` fuer den
  sofortigen ersten Lauf unabhaengig vom Schedule.

Sicherheitshinweis in den Function-Docs: keine `PSCredential`/`SecureString`-Werte in `-Parameters`
- `Export-Clixml` verschluesselt SecureStrings per DPAPI nur fuer das aktuelle Windows-Konto; laeuft
der Job unter einem anderen Konto (Dienstkonto/Proxy), schlaegt die Entschluesselung fehl. Fuer
erhoehte Rechte stattdessen einen dedizierten Agent-Proxy (`New-sqmAgentProxy`) verwenden.

Beim Live-Test per `-WhatIf` gegen DEV01 (workgroup, kein Domaenen-Trust) zwei Dinge gefunden und
korrigiert:
- Ein Bug in der Step-Schleife: die lokale Variable hiess `$command` - kollidiert case-insensitiv
  mit dem typisierten Pflichtparameter `$Command` ([hashtable[]]). PowerShell erzwingt bei jeder
  Zuweisung an eine parametertypisierte Variable weiterhin deren Typ; die Zuweisung des generierten
  Kommando-Strings brach deshalb bei JEDEM echten Aufruf mit "Cannot convert ... to Hashtable[]" ab
  - unabhaengig von `-WhatIf`. Fix: umbenannt zu `$stepCommand`.
- `-SqlCredential` ergaenzt (optional, wie bei `New-sqmAgentProxy`): ohne Domaenen-Trust zum
  `-SqlInstance` schlagen die internen `Get/New/Set-DbaAgentJob*`-Aufrufe sonst mit Windows-Auth
  fehl. Aendert nichts daran, wie der Job-Step selbst spaeter authentifiziert (siehe .NOTES) - gilt
  nur fuer die Verbindung, mit der der Job ANGELEGT wird.

Beide Fixes und alle Pfade (Single-Step, Multi-Step-Kette mit Daily/Weekly-Schedule, `-AppendStep`
gegen einen echten vorhandenen Job inkl. automatischer `GoToNextStep`-Umstellung des bisher letzten
Steps, Allowlist-Ablehnung eines Tippfehler-Funktionsnamens) per `-WhatIf` gegen DEV01 verifiziert.
Echte Job-Anlage (ohne `-WhatIf`) erfordert eine elevated PowerShell-Session (Schreibzugriff auf
`C:\Program Files\...` - gilt fuer alle `New-sqm*Job`-Funktionen dieses Moduls) und wurde in dieser
Session mangels Elevation nicht ausgefuehrt.

## [1.9.78.0] — 2026-08-10

### Feature: `Export-sqmDatabaseLogins` / `Import-sqmDatabaseLogins` / `Sync-sqmDatabaseLogins`

Hintergrund: Datenbanken wie `TradingDB` werden regelmaessig von Prod nach Test kopiert und dort
per `Invoke-sqmRestoreDatabase` restored. Die Datenbank enthaelt ca. 1500 SQL-Server-Logins als
Datenbank-User; die zugehoerigen Server-Logins mit den aktuellen Kennwoertern liegen nur auf Prod
und aendern sich dort von Zeit zu Zeit (Passwortrichtlinie/Ablauf) - Test bekommt das nie
mitgeteilt. Nach einem Refresh landen die Datenbank-User zwar korrekt (mit Prod-SIDs) in der
Test-DB, aber ein ggf. bereits vorhandenes gleichnamiges Test-Login hat eine andere SID und/oder
ein veraltetes Kennwort - Endanwender koennen sich mit ihrem aktuellen Prod-Kennwort nicht an Test
anmelden.

Prod und Test koennen dabei in unterschiedlichen, sich gegenseitig nicht sehenden Domaenen/Netzen
liegen (muss aber nicht so sein) - eine gleichzeitige Live-Verbindung von einer Kontrollmaschine zu
beiden Instanzen (wie es das bestehende `Copy-sqmLogins` voraussetzt) ist deshalb keine verlaessliche
Annahme. Die neue Loesung ist daher rein dateibasiert:

- **`Export-sqmDatabaseLogins`** verbindet sich NUR zur Quelle (Prod), ermittelt die SQL-Auth-User
  einer Datenbank, schliesst sysadmin-/`sa`-/System-Logins ohne Override-Moeglichkeit aus, und
  schreibt pro Login einen eigenstaendigen, idempotenten T-SQL-Block (SID + Kennwort-Hash +
  Policy-Flags) in ein menschenlesbares, auch manuell in SSMS ausfuehrbares Skript an einen
  beliebigen Pfad. Jeder Block prueft zusaetzlich zur Laufzeit erneut, ob das Ziel-Login sysadmin/
  `sa` ist, und laesst es dann unangetastet - ein zweites, unabhaengiges Sicherheitsnetz, das auch
  bei versehentlicher Ausfuehrung gegen die falsche Instanz greift.
- **`Import-sqmDatabaseLogins`** verbindet sich NUR zum Ziel (Test), liest die von einem externen,
  nicht von diesem Modul gesteuerten Kopiervorgang dorthin transportierte Datei, deaktiviert/
  reaktiviert die konfigurierte PBM-Policy exakt wie `Copy-sqmLogins`, wendet jeden Login-Block
  einzeln an (eigenes Status-Ergebnis pro Login: `Success`/`SkippedSysadmin`/
  `SkippedSidCollision`/`Failed`) und ruft abschliessend `Repair-DbaDbOrphanUser` auf.
- **`Sync-sqmDatabaseLogins`** ist ein reiner Orchestrierungs-Wrapper fuer den Fall, dass eine
  Kontrollmaschine tatsaechlich beide Instanzen erreicht: Export in eine Temp-Datei, sofort
  Import, Temp-Datei loeschen - keine eigene Fachlogik, deckt beide Konnektivitaets-Faelle mit
  denselben zwei Bausteinen ab.

`Invoke-sqmRestoreDatabase` selbst wurde NICHT veraendert (kein zusaetzlicher Parameterpfad in einer
bereits sehr umfangreichen, AG-sensiblen Funktion) - fuer Datenbanken mit eigenstaendigen SQL-Logins
wie `TradingDB` wird `Sync-sqmDatabaseLogins` (oder das Export-/Import-Paar) direkt im Anschluss an
den Restore aufgerufen, siehe Verweis in dessen `.NOTES`.

## [1.9.77.0] — 2026-08-08

### Feature: `Invoke-sqmPerfBaseline` erfasst jetzt direkt CPU% und Memory (MB)

Anwenderwunsch: neben Wait Stats und Perf-Counter-Deltas sollen CPU und Memory auch direkt
ausgewertet werden. Jeder Snapshot (`-Action Capture`) enthaelt jetzt zusaetzlich eine
Momentaufnahme aus `sys.dm_os_ring_buffers` (CPU%) und `sys.dm_os_process_memory` /
`sys.dm_os_sys_memory` (SQL-, Available- und Total-Memory in MB), gespeichert als
`DirectMetrics`-Feld im Baseline-JSON. Da es sich - anders als Wait Stats/Perf Counter - um
Momentwerte statt kumulative Zaehler handelt, zeigt `-Action Compare` sie nicht als Delta,
sondern als neue Sektion "CPU & Memory (Zeitpunkt der Erfassung)" mit A/B nebeneinander (HTML-
Report + Rueckgabeobjekt `.DirectMetrics`). Baseline-Dateien von vor diesem Feature (kein
`DirectMetrics`-Feld) werden erkannt und im Report als "Nicht verfuegbar" markiert statt einen
Fehler zu werfen.

Die dafuer noetigen DMV-Queries (CPU-Ring-Buffer, Memory) gab es in `Get-sqmServerUtilization`
bereits einzeln; beide wurden in den neuen privaten Helper `Get-sqmDirectCpuMemory` (ein
DMV-Call via `OUTER APPLY` statt zwei getrennte Queries) ausgelagert und `Get-sqmServerUtilization`
darauf umgestellt, um die Query-Logik nicht zu duplizieren.

**Live gegen Docker-Testcontainer (`mssql-2022-test`) verifiziert:** Capture, Compare (inkl.
neuer HTML-Sektion), sowie der Ruecksprung auf einen synthetischen Alt-Snapshot ohne
`DirectMetrics`. Dabei zeigte sich ein Bug in der ersten Implementierung: `CROSS APPLY` verhaelt
sich wie ein Inner Join, sodass bei leerem Ring-Buffer (z. B. kurz nach Instanz-Neustart, wie im
frisch gestarteten Testcontainer) die komplette Ergebniszeile inkl. Memory-Werten wegfiel - mit
`OUTER APPLY` behoben, CPU% faellt in diesem Fall korrekt auf 0 zurueck statt Memory mit
wegzureissen.

## [1.9.76.0] — 2026-08-07

### Fix: `Invoke-sqmRestoreDatabase` scheiterte beim AG-Rejoin mit "RecoveryModel ... is not Full, but Simple"

Vorfall auf `SQL01`: Restore von `Test` aus einem Backup, das (oder dessen Quelldatenbank)
in SIMPLE Recovery stand. Restore, User-Import und Owner-Zuweisung liefen erfolgreich durch, aber
`Add-DbaAgDatabase` scheiterte zuverlaessig mit "RecoveryModel of database [Test] is not Full, but
Simple" - eine AG verlangt zwingend Full Recovery mit luecklosser Log-Chain.

Vor dem eigentlichen Rejoin-Versuch wird das Recovery Model jetzt geprueft; steht es nicht auf
FULL, stellt die Funktion automatisch um (`ALTER DATABASE ... SET RECOVERY FULL`) und erstellt
sofort danach ein FULL-Backup - SET RECOVERY FULL allein reicht nicht, bis zum naechsten
FULL-Backup verhaelt sich die Datenbank weiterhin wie SIMPLE ("pseudo-simple"), das haette
`Add-DbaAgDatabase` also unveraendert scheitern lassen. Neuer Ergebniseintrag `Action =
EnsureFullRecoveryModel` zeigt, ob/dass umgestellt wurde.

### Feature: `Invoke-sqmRestoreDatabase` findet das Backup automatisch, wenn nur `-DatabaseName` angegeben wird

Bisher musste immer `-BackupFile` oder `-BackupFiles` angegeben werden. Neuer Parameter-Set
`FromHistory`: wird WEDER `-BackupFile` NOCH `-BackupFiles` angegeben, wird `-DatabaseName`
zwingend erforderlich, und die aktuellste Wiederherstellungskette (neuestes Full plus alle
seitherigen Diff/Log-Backups) wird automatisch aus der Backup-Historie der Instanz ermittelt
(`Get-DbaDbBackupHistory -Database <name> -Last`, d.h. msdb.dbo.backupset) und zum
spaetestmoeglichen Zeitpunkt wiederhergestellt - der Aufrufer muss keinen Dateipfad mehr kennen:

```
Invoke-sqmRestoreDatabase -SqlInstance "SQL01" -DatabaseName "AdventureWorks"
```

Gegen DEV01 verifiziert (`-WhatIf`): die Funktion findet und verwendet korrekt die tatsaechlich
neueste Full-Backup-Datei aus der Historie, ohne dass ein Pfad angegeben wurde.

### Fix: Backup-Zielverzeichnis-Pruefung verlangte "User-Db" statt der tatsaechlich verwendeten "Usr-db"

`Invoke-sqmUserDatabaseBackup` verlangte bislang, dass der Backup-Pfad auf "User-Db" endet - eine
andere Schreibweise als die im Rest des Moduls tatsaechlich verwendete und angelegte "Usr-db"
(siehe `New-sqmOlaUsrDbBackupJob`: legt real `<BackupDirectory>\Usr-db` an). Ein voellig
regelkonformer, von den eigenen Backup-Job-Funktionen selbst angelegter Pfad waere von
`Invoke-sqmUserDatabaseBackup` also faelschlich abgelehnt worden. Dieselbe falsche Annahme
("User-db" statt "Usr-db") steckte auch in `Invoke-sqmTsmConfiguration`s Standard-INCLUDE-Regel -
das TSM-INCLUDE zeigte auf einen Ordner, den keine der Backup-Job-Funktionen je befuellt, das
tatsaechliche "Usr-db"-Verzeichnis waere von TSM nie gesichert worden. Beide jetzt auf "Usr-db"
korrigiert.

## [1.9.75.0] — 2026-08-07

### Fix: `Show-sqmToolGui` markierte Alternativ-Parameter (z.B. BackupFile/BackupFiles) faelschlich als Pflichtfeld

Die Label-Anzeige im GUI-Launcher markierte ein Parameterfeld mit einem fett gedruckten "*"
(Pflichtfeld), sobald IRGENDEINE seiner `ParameterAttribute`-Auspraegungen `Mandatory = $true`
gesetzt hatte - unabhaengig vom Parameter-Set. Bei `Invoke-sqmRestoreDatabase` ist `-BackupFile`
nur im Set `SingleFile`, `-BackupFiles` nur im Set `Sequence` Mandatory - beides sind
Alternativen, keine zwei gleichzeitig auszufuellenden Pflichtfelder. Das GUI zeigte deshalb bei
BEIDEN ein "*", obwohl nur eines gebraucht wird - genau dieselbe Fehlerklasse, die fuer die
Run-Button-Validierung bereits in 1.9.43.0 behoben wurde, hier aber nie nachgezogen.

Fix: Die Mandatory-Pruefung fuer das Label vergleicht jetzt wie die Run-Validierung ueber
`Command.ParameterSets` - "*" (fett) erscheint nur noch, wenn ein Parameter in JEDEM
Parameter-Set der Funktion Pflicht ist (also unbedingt noetig, egal welches Set gewaehlt wird).
Parameter, die nur in EINIGEN Sets Pflicht sind (Alternativen wie BackupFile/BackupFiles),
bekommen stattdessen ein leichteres "+"-Zeichen; der Tooltip nennt das/die betroffene(n)
Parameter-Set(s). Betrifft neben `Invoke-sqmRestoreDatabase` auch `Get-sqmDiskBlockSize`,
`Get-sqmServerSetting` und `New-sqmRestoreDatabaseJob`, die dasselbe Alternativ-Muster haben.

### Feature: `New-sqmBackupMaintenanceJob` liest den Jobnamen jetzt aus der Konfiguration

`-JobName` hatte bisher den fest verdrahteten Default `'sqm-BackupMaintenance-FULL'` -
unabhaengig vom gewaehlten `-BackupType`. Ein Aufruf mit `-BackupType DIFF` ohne `-JobName` legte
also einen SQL-Agent-Job an, der `sqm-BackupMaintenance-FULL` hiess, obwohl er tatsaechlich ein
DIFF-Job war.

`-JobName` hat jetzt keinen festen Default mehr; ohne explizite Angabe wird der Name aus der
Konfiguration gelesen, abhaengig vom gewaehlten `-BackupType`
(`Set-sqmConfig -BackupMaintenanceJobNameFull/-Diff/-Log`), analog zum bereits bestehenden Muster
bei `New-sqmOlaUsrDbBackupJob` (`OlaJobNameFull/Diff/Log`). Ist auch das nicht konfiguriert, greift
weiterhin ein typspezifischer Default (`sqm-BackupMaintenance-<BackupType>`), diesmal korrekt
abhaengig vom Typ statt immer "FULL".

Im GUI-Launcher (`Show-sqmToolGui`) fuellt eine Auswahl in der BackupType-Dropdown-Liste (FULL/
DIFF/LOG) das JobName-Feld jetzt automatisch mit dem konfigurierten bzw. Default-Namen - der
Anwender muss ihn im Regelfall nicht mehr selbst eintippen, kann ihn danach aber weiterhin frei
ueberschreiben.

Alle drei Aenderungen gegen DEV01 verifiziert (Jobname-Aufloesung inkl. mit und ohne konfiguriertem
Wert; DEV01 selbst war waehrend eines Teils der Tests wegen eines offensichtlich voruebergehenden
DNS-Ausfalls im Labor nicht erreichbar - unabhaengig von dieser Aenderung, die Namensaufloesung
selbst wurde unabhaengig davon per direktem Objektvergleich bestaetigt).

## [1.9.74.0] — 2026-08-07

### Fix: Get-sqmLoginSettings-Bericht zeigte DefaultDatabase/DefaultLanguage nicht an

Die zurueckgegebenen Objekte enthalten `DefaultDatabase` und `DefaultLanguage` (die CSV hatte sie
deshalb schon immer, da sie die vollen Objekte exportiert) - TXT und HTML liessen beide Felder
aber aus. Beide Spalten jetzt in TXT (unter jedem Login) und HTML (eigene Tabellenspalten,
HTML-encodiert) ergaenzt. Gegen DEV01 verifiziert.

## [1.9.73.0] — 2026-08-07

### Feature: HTML-Report fuer drei weitere Funktionen ergaenzt

`Get-sqmAlwaysOnFailoverHistory`, `Get-sqmTlsStatus` und `Invoke-sqmInstanceInventory` schrieben
bislang nur TXT + CSV, obwohl sie wie die anderen "voll ausgebauten" Reports (z.B.
`Get-sqmSysadminAccounts`) laengst einen sinnvoll farbcodierbaren Status pro Zeile berechnen. Alle
drei bekommen jetzt zusaetzlich einen HTML-Report im etablierten Stil (`ConvertTo-sqmHtmlReport`):

- `Get-sqmAlwaysOnFailoverHistory`: FailoverType farblich markiert (Forced=rot, Automatic=gelb,
  Planned=gruen).
- `Get-sqmTlsStatus`: Status farblich markiert (Critical=rot, Warning=gelb, OK=gruen), Ergebnisse
  nach Schweregrad sortiert.
- `Invoke-sqmInstanceInventory`: alle TXT-Abschnitte (Instanz, Datenbanken, Logins, Linked Server,
  Agent Jobs, Konfigurationsabweichungen, Always On) als HTML-Tabellen; Datenbanken ohne
  Vollsicherung und sysadmin-Logins gelb markiert, fehlgeschlagene Agent-Jobs rot. Bekam dabei
  auch den bislang fehlenden `-NoOpen`-Switch und das automatische Oeffnen des Reports, analog zu
  den anderen Funktionen.

Alle drei zusaetzlich gegen DEV01 verifiziert (Instance Inventory und TLS-Status remote, Failover-
Historie lokal - RPC-Zugriff auf das entfernte Application-Event-Log ist in diesem Workgroup-Labor
ohne Domaene nicht verfuegbar, unabhaengig von dieser Aenderung).

## [1.9.72.0] — 2026-08-07

### Feature: 33 weitere Report-Funktionen bekommen ein eigenes Unterverzeichnis

`C:\System\WinSrvLog\MSSQL` (der Standard-Ausgabepfad) sammelte die TXT/CSV/HTML-Dateien von
mittlerweile ueber 40 verschiedenen Funktionen gemischt im selben flachen Ordner - die Anzahl der
Dateien darin wuchs entsprechend schnell. `Get-sqmServerHardwareReport` machte es von Anfang an
richtig (eigenes Unterverzeichnis `HardwareReports`); alle anderen schrieben direkt in die Wurzel.

33 weitere Funktionen (siehe Liste unten) bekommen jetzt jeweils ihr eigenes Unterverzeichnis nach
demselben Muster, z.B. `Get-sqmSysadminAccounts` -> `SysadminAccounts`, `Get-sqmDatabaseHealth` ->
`DatabaseHealth`. Die drei Listener-Migrationsschritte (`Prepare-sqmListenerForMigration`,
`Move-sqmAlwaysOnListener`, `Complete-sqmListenerMigration`) teilen sich bewusst EIN Verzeichnis
(`ListenerMigration`), da sie Phasen desselben Vorgangs sind. Reine Pfad-Aenderung an den jeweiligen
`-OutputPath`-Standardwerten, keine Aenderung an der Report-Erstellung selbst. Bereits vorhandene
Dateien im Wurzelordner bleiben unangetastet liegen - nur neue Laeufe landen im Unterordner.

Nebenbei vereinheitlicht: mehrere Funktionen nutzten bislang einen hartcodierten Pfad-String statt
der zentralen `Get-sqmDefaultOutputPath`, wodurch eine ueber `Set-sqmConfig` gesetzte abweichende
`OutputPath`-Konfiguration fuer sie ignoriert wurde. Jetzt einheitlich ueber die zentrale Funktion.

**Bugfix dabei gefunden**: `Get-sqmServerUtilization` legte sein Ausgabeverzeichnis nie selbst an -
das fiel nie auf, solange `$OutputPath` auf die (durch andere Funktionen laengst vorhandene) flache
Wurzel zeigte. Mit eigenem Unterverzeichnis schlug der erste Lauf mit "Could not find a part of the
path" fehl. Verzeichniserstellung ergaenzt, gegen DEV01 verifiziert.

Betroffene Funktionen (neues Unterverzeichnis in Klammern): Get-sqmSpnReport (SpnReports),
Get-sqmCertificateReport (CertificateReports), Get-sqmAgentJobScheduleReport (AgentJobSchedule),
Get-sqmAlwaysOnHealthReport (AlwaysOnHealth), Get-sqmDiskSpaceReport (DiskSpaceReports),
Compare-sqmServerConfiguration (ServerConfigCompare), Get-sqmADMemberGroups (ADMemberGroups),
Get-sqmDatabaseHealth (DatabaseHealth), Compare-sqmAlwaysOnRoles (AlwaysOnRoleCompare),
Get-sqmADGroupMembersRecursive + Get-sqmADGroupMembers (ADGroupMembers, geteilt - rekursive und
nicht-rekursive Variante desselben Reports), Get-sqmServerUtilization (ServerUtilization),
Compare-sqmAlwaysOnLogins (AlwaysOnLoginCompare), Get-sqmSysadminAccounts (SysadminAccounts),
Export-sqmAlwaysOnConfiguration (AlwaysOnConfiguration), Get-sqmDistributedAgHealth
(DistributedAgHealth), Export-sqmDatabaseDocumentation (DatabaseDocumentation),
Get-sqmServiceBrokerHealth (ServiceBrokerHealth), Invoke-sqmLoginAudit (LoginAudit),
Invoke-sqmSetupReport (SetupReports), Set-sqmDatabaseOwner (DatabaseOwnerChanges),
Enable-sqmServiceBroker (ServiceBroker), Invoke-sqmServiceBrokerAlwaysOn (ServiceBrokerAlwaysOn),
Invoke-sqmDistributedFailover (DistributedFailover), New-sqmDistributedAvailabilityGroup
(DistributedAG), Prepare-sqmListenerForMigration + Move-sqmAlwaysOnListener +
Complete-sqmListenerMigration (ListenerMigration, geteilt), Invoke-sqmAlwaysOnSetup
(AlwaysOnSetup), Invoke-sqmCollationChange (CollationChange), Invoke-sqmTsmConfiguration
(TsmConfiguration), Invoke-sqmSsisConfiguration (SsisConfiguration), Set-sqmSsrsConfiguration
(SsrsConfiguration), Install-sqmCertificate (CertInstall).

## [1.9.71.0] — 2026-08-07

### Feature: Get-sqmLoginSettings schreibt jetzt automatisch einen Bericht

Bisher gab `Get-sqmLoginSettings` nur Objekte zurueck; ein CSV+HTML-Export existierte, war aber
rein opt-in (nur bei explizit angegebenem `-OutputPath`), erzeugte keine TXT-Datei, und das HTML
war eine generische `ConvertTo-Html -Fragment`-Tabelle ohne jede farbliche Kennzeichnung - obwohl
die Funktion pro Login laengst ein `RiskLevel`/`RiskIcon` berechnet (Critical/Warning/OK/N-A).

`-OutputPath` hat jetzt einen Standardwert (`<Modul-Standardpfad>\LoginSettings` - eigenes
Unterverzeichnis, analog zu `Get-sqmServerHardwareReport`\HardwareReports) und der Bericht wird
bei jedem Aufruf automatisch geschrieben:
    LoginSettings_<instanzen>_<datum>.html   - nach RiskLevel farblich markiert (rot/gelb/gruen)
    LoginSettings_<instanzen>_<datum>.txt    - gruppiert nach Critical/Warning
    LoginSettings_<instanzen>_<datum>.csv    - maschinenlesbar
Rueckgabewert (flache Login-Objektliste) bleibt unveraendert - bestehende Aufrufe/Pipelines
brechen nicht.

Gegen DEV01 bestaetigt: HTML korrekt nach Risiko sortiert und eingefaerbt (Critical/Warning rot/
gelb, N/A ungefaerbt), TXT korrekt gruppiert, CSV vollstaendig.

## [1.9.70.0] — 2026-08-07

### Fix: Setup-Report zeigte JEDE Datenbank als "Never" gesichert, unabhaengig vom echten Stand

Die Datenbank-Tabelle in `Invoke-sqmSetupReport` las `$db.LastFullBackupDate` - diese Property
existiert auf dem SMO/dbatools-Datenbankobjekt gar nicht (richtiger Name: `LastBackupDate`). Der
Tippfehler warf keinen Fehler, PowerShell liefert bei einer nicht existierenden Property auf
diesem Objekttyp stillschweigend `$null` zurueck - `$lastBackup` war deshalb fuer JEDE Datenbank
auf JEDER Instanz immer `$null`, und die Spalte "Letzte Vollsicherung" zeigte ausnahmslos "Never",
auch wenn tatsaechlich taeglich gesichert wurde.

Zusaetzlich liefert SMO fuer eine Datenbank OHNE jede Vollsicherung nicht `$null`, sondern
`DateTime.MinValue` (01.01.0001) - ein "wahrer" Wert in PowerShell. Die reine Umbenennung auf
`LastBackupDate` haette fuer echte "nie gesicherte" Datenbanken deshalb eine astronomische
Tageszahl statt "Never" erzeugt; eine zusaetzliche `Year -gt 1900`-Prufung faengt das ab.

Gegen DEV01 bestaetigt: Datenbanken mit vorhandener Vollsicherung zeigen jetzt den echten
Tagesabstand ("4 days" statt immer "Never"), echte Nie-gesichert-Faelle zeigen weiterhin korrekt
"Never".

## [1.9.69.0] — 2026-08-07

### Fix: Get-sqmSpnReport meldete SPNs der AG-Partnerreplik als Unexpected

Folgefix zu 1.9.68.0: dieselbe Ursache (geteiltes Dienstkonto ueber alle AG-Repliken +
Listener), aber fuer die Partnerreplik selbst statt nur fuer den Listener. Der generische
Soll-/Ist-Vergleich kennt nur die 4 eigenen Instanz-SPNs - SPNs, die im `setspn -L`-Ergebnis
auftauchen, aber zu einer anderen Replik derselben AG gehoeren (z.B. `SQL02` im Bericht
von `SQL01`), wurden faelschlich als `Unexpected` gemeldet, obwohl das im AG-Kontext mit
geteiltem Dienstkonto normal und korrekt ist.

`Get-sqmSpnReport` ermittelt jetzt zusaetzlich ueber `sys.availability_replicas` die
Partnerrepliken der lokalen AG(s) und erkennt SPNs, deren Host-Anteil zu einer Partnerreplik
gehoert, als `OK` mit erklaerendem Hinweis ("AlwaysOn Partner-SPN (Replik: ..., gemeinsames
Dienstkonto) - kein Handlungsbedarf."). Die dabei entstehende veraltete generische
`Unexpected`-Zeile fuer dieselbe SPN wird durch dieselbe Bereinigung wie in 1.9.68.0 entfernt
(jetzt erweitert um das Partner-SPN-Notat). Echte, nicht einer bekannten Replik oder dem Listener
zuordenbare Fremd-SPNs werden weiterhin als `Unexpected` gemeldet.

## [1.9.68.0] — 2026-08-07

### Fix: Get-sqmSpnReport zeigte Listener-SPNs doppelt mit widerspruechlichem Status

Bei einer AlwaysOn-Instanz, deren Repliken und Listener dasselbe Dienstkonto nutzen (Kerberos
zum Listener setzt das praktisch voraus), liefert `setspn -L` fuer dieses eine Konto auch die
SPNs der anderen Repliken und des Listeners zurueck. Der generische Soll-/Ist-Vergleich kennt
aber nur die 4 eigenen Instanz-SPNs und markierte alles andere - inklusive der Listener-SPNs -
pauschal als `Unexpected`. Der separate, spaeter laufende AG-Listener-Check bewertete dieselben
SPNs anschliessend korrekt gegen die Listener-Erwartungsliste (`OK`/`Missing`), fuegte dafuer aber
nur eine ZUSAETZLICHE Zeile hinzu statt die aeltere zu ersetzen - dieselbe SPN stand danach
zweimal im Bericht, einmal `[Unexpected]` und einmal `[OK]`.

Beispiel (2-Knoten-AG, Listener `AG01`, geteiltes Dienstkonto):

```
MSSQLSvc/AG01:1433 [Unexpected]   <- generischer Vergleich, kennt Listener-SPNs nicht
MSSQLSvc/AG01:1433 [OK]           <- Listener-Check, korrekt
```

Nach dem Listener-Check wird jetzt die veraltete generische `Unexpected`-Zeile fuer jede SPN
entfernt, die der Listener-Check bereits eigenstaendig bewertet hat - die praezisere
Listener-Bewertung bleibt als einzige Zeile stehen. Echte Fremd-SPNs (z.B. der anderen AG-Replik)
werden weiterhin unveraendert als `Unexpected` gemeldet.

## [1.9.67.0] — 2026-08-07

### Fix: Kunden-Installation synchronisierte dbatools bei JEDER Installation neu, auch wenn aktuell

Im Kunden-Zweig von `Install.ps1` (Quelle `<Freigabe>\...` bzw. `\\<Freigabe>\...`) lief `robocopy ... /MIR`
fuer `dbatools` und `dbatools.library` bislang bedingungslos bei jeder Installation - anders als
der PSGallery-Zweig gab es keinen "ist eh schon aktuell"-Kurzschluss. `/MIR` muss dafuer den
kompletten Dateibaum auf beiden Seiten enumerieren und vergleichen (dbatools: mehrere tausend
kleine `.ps1`-Dateien), ueber die Citrix-Freigabe `\\<Freigabe>\` mit spuerbarer Latenz pro Datei -
das dauerte lange, selbst wenn am Ende nichts zu kopieren war.

Jetzt wird vorab die hoechste Versions-Ordnernummer auf Quelle und Ziel verglichen
(`Get-sqmModuleFolderVersion`); stimmen sie ueberein, wird robocopy fuer das jeweilige Modul
komplett uebersprungen. Muss synchronisiert werden (fehlende/veraltete Installation), laeuft
robocopy zusaetzlich mit `/MT:8` (Multithread) statt seriell.

## [1.9.66.0] — 2026-08-07

### Fix: SQL-Browser-Check meldete laufenden/gestoppten Dienst als "nicht installiert"

`sys.dm_server_services` listet nur den SQL Server-, Agent- und ggf. Full-Text-Dienst DER
VERBUNDENEN INSTANZ - der SQL Server Browser ist maschinenweit und taucht dort NIE auf. Die in
1.9.65.0 eingefuehrte Abfrage (`servicename LIKE '%Browser%'`) lieferte deshalb *immer* 0 Zeilen
und meldete den Browser dauerhaft als "OK (nicht installiert)", unabhaengig vom tatsaechlichen
Zustand - auch wenn er lief oder nur gestoppt/deaktiviert war.

Gegen DEV01 bestaetigt: `sys.dm_server_services` zeigt dort ausschliesslich Engine + Agent, kein
Browser-Eintrag, obwohl der Dienst laeuft (Start: Automatic).

Ersetzt durch `xp_servicecontrol N'QUERYSTATE', N'SQLBROWSER'` fuer den Laufzustand und
`xp_regread` gegen `HKLM\SYSTEM\CurrentControlSet\Services\SQLBrowser\Start` fuer den Starttyp -
beides weiterhin ohne WinRM, ueber die bestehende SQL-Verbindung.

## [1.9.65.0] — 2026-08-06

### Feature: SQL-Browser-Dienststatus im Setup-Report

`Invoke-sqmSetupReport` prueft jetzt zusaetzlich den Status des SQL Server Browser-Dienstes
(`sys.dm_server_services`, `servicename LIKE '%Browser%'`) und weist ihn im Abschnitt
"Server-Level Features" aus. Laeuft der Dienst, erscheint eine Warnung (orange): der Browser
ermoeglicht per UDP 1434 das Auffinden benannter Instanzen und ihrer dynamischen Ports im
Netzwerk und ist nur fuer genau diesen Fall noetig - laeuft er unnoetig mit, ist das ein
zusaetzlicher Angriffsvektor zur Instanz-Enumeration. Ist er gestoppt oder nicht installiert,
erscheint OK (gruen).

## [1.9.64.0] — 2026-08-05

### Fix: PBM-Policy-Handling scheiterte unter PowerShell 7 STILLSCHWEIGEND

Die dbatools-PBM-Cmdlets setzen den SMO-PolicyStore voraus und brechen unter PowerShell 7 mit
"Get-DbaPbmStore: This command is not supported on Linux or macOS" ab. Zusammen mit
`-ErrorAction SilentlyContinue` bzw. der `-ContinueOnError`-Auswertung fuehrte das zu einem
lautlosen Fehlschlag: die Policy wurde nie deaktiviert, der Aufrufer lief ungeschuetzt weiter.

Gegen DEV01 unter beiden Versionen gemessen (identisches Skript, identische Instanz):

| | PowerShell 5.1 | PowerShell 7 |
|---|---|---|
| Policy nach Disable | `is_enabled=0` | **unveraendert `1`** |
| `syspolicy_server_trigger` | von PBM entfernt | bleibt bestehen |
| `CREATE LOGIN ... FROM WINDOWS` | erfolgreich | **blockiert** |

Bemerkenswert dabei (und ebenfalls verifiziert): SQL Server entfernt den
`syspolicy_server_trigger` automatisch, sobald keine aktivierte "On Change: Prevent"-Policy mehr
existiert, und legt ihn beim Aktivieren neu an - die Trigger-Existenz wird von PBM selbst
verwaltet.

Fix: `Set-sqmSqlPolicyState` nutzt jetzt ausschliesslich T-SQL (`msdb.dbo.syspolicy_policies` zum
Pruefen, `msdb.dbo.sp_syspolicy_update_policy` zum Umschalten) statt der dbatools-PBM-Cmdlets,
inklusive Verifikation des Ergebnisses statt "keine Exception = Erfolg". Verhaelt sich unter
PS 5.1 und PS 7 identisch - beide Wege gegen DEV01 nachgewiesen.

Vollstaendiges Audit des Moduls auf weitere Betroffene: dbatools 2.8.2 sperrt genau 6 Befehle
ausserhalb der Windows PowerShell (`Copy-DbaSsisCatalog`, `Export-DbaCredential`,
`Export-DbaLinkedServer`, `Get-DbaPbmStore`, `Get-DbaSsisEnvironmentVariable`,
`New-DbaSsisCatalog`). Davon nutzt sqmSQLTool nur den PBM-Pfad, an genau zwei Stellen:
`Set-sqmSqlPolicyState` (oben) und `Invoke-sqmRestoreDatabase` (Policy-Deaktivierung vor dem
Restore, dort ebenfalls mit `-ErrorAction SilentlyContinue` und damit lautlos) - beide auf die
Katalogsicht umgestellt. Die uebrigen vier Befehle kommen im Modul nicht vor.

## [1.9.63.0] — 2026-08-05

### Neu: Warnung, wenn die "temporaere" Rolle in Wahrheit dauerhaft ueber eine Gruppe besteht

Auf SQL01 stellte sich heraus, dass die betroffenen Logins die sysadmin-Rolle bereits
ueber AD-Gruppenmitgliedschaft besassen. Das hat eine Konsequenz, die ueber den Bug aus 1.9.61.0
hinausgeht und die Kernzusage dieser Funktion beruehrt: `ALTER SERVER ROLE ... DROP MEMBER`
entfernt beim Entzug nur die DIREKTE Mitgliedschaft. Eine ueber eine Gruppe geerbte Berechtigung
bleibt danach unveraendert bestehen - die zeitliche Befristung waere also nur scheinbar gegeben,
und niemand haette es bemerkt, weil das Tool sauberen Erfolg meldete.

Neu in `Invoke-sqmTempSysadminAction`:
- Beim Grant wird vorab geprueft, ob die Rolle bereits ueber einen anderen Pfad wirksam ist
  (effektiv ja, direkt nein). Ist das so, wird die zusaetzliche direkte Mitgliedschaft zwar
  vergeben (sie schafft einen sauberen, befristeten Audit-Eintrag), aber mit einer WARNUNG in
  Logfile und Eventlog (EventId 9011) versehen, dass die geerbte Berechtigung davon unberuehrt
  bleibt.
- Beim Revoke wird NACH dem Entzug geprueft, ob der Login weiterhin effektiv Mitglied ist. Falls
  ja, warnt das Tool ausdruecklich (Logfile + Eventlog, EventId 9012), dass die privilegierten
  Rechte NICHT beendet wurden und dafuer die Gruppenmitgliedschaft angepasst werden muss.

Bewusst als Warnung und nicht als Abbruch umgesetzt: die zusaetzliche direkte Mitgliedschaft ist
fuer die Nachvollziehbarkeit (wer war wann per Ticket erhoeht) durchaus sinnvoll - sie darf nur
nicht mit einer echten Befristung verwechselt werden.

Verifiziert gegen DEV01, dass der Normalfall (keine geerbten Rechte) unveraendert und ohne
Fehlalarm durchlaeuft. Der geerbte Fall selbst liess sich in der Testumgebung nicht nachstellen
(Workgroup, keine Domaene, kein `BUILTIN\Administrators`-Login) - die Einzelbausteine der
Erkennung (`IS_SRVROLEMEMBER()` effektiv, Katalogsicht direkt) sind aber jeweils belegt.

## [1.9.62.0] — 2026-08-05

### Fix: `Get-sqmLoginSettings` untertrieb sysadmin-Privilegien, die ueber AD-Gruppen geerbt sind

Direkte Folge der Erkenntnis aus 1.9.61.0: die `IsSysAdmin`-Spalte pruefte ausschliesslich die
direkte Mitgliedschaft (`sys.server_role_members`). Ein Login, das nur ueber eine Windows-/
AD-Gruppe sysadmin ist, taucht dort gar nicht auf - der Sicherheitsreport wies ihn also als
harmlos aus, obwohl er dieselben Vollrechte hat. Fuer einen Report, dessen Zweck das Aufspueren
privilegierter Konten ist, ist das die gefaehrlichere Fehlrichtung.

Umgestellt auf "privilegiert ueber IRGENDEINEN Pfad" - bewusst die Kombination beider Quellen
statt eines simplen Austauschs, weil beide je nach Richtung untertreiben:
`IS_SRVROLEMEMBER()` erfasst die Vererbung ueber Gruppen, liefert aber seinerseits `0` fuer
manche direkten Mitglieder (auf DEV01 mit `NT Service\MSSQLSERVER` reproduziert);
`sys.server_role_members` erfasst nur direkte Mitgliedschaft. `IsSysAdmin` ist jetzt wahr, wenn
eine der beiden Quellen anschlaegt (`ISNULL()`-gesichert, damit nicht aufloesbare Logins - z.B.
verwaiste AD-Konten, `IS_SRVROLEMEMBER()` liefert dann NULL - nicht faelschlich als privilegiert
gelten).

Neue Spalte `IsSysAdminDirect` weist die direkte Mitgliedschaft weiterhin separat aus. Weichen
beide ab (`IsSysAdmin=True`, `IsSysAdminDirect=False`), sind die Rechte ueber eine Gruppe geerbt
und lassen sich nicht per `ALTER SERVER ROLE ... DROP MEMBER` am Login selbst entziehen, sondern
nur ueber die Gruppenmitgliedschaft - eine betrieblich wichtige Unterscheidung. `RiskLevel`
bewertet weiterhin auf Basis von `IsSysAdmin`, jetzt also inklusive geerbter Privilegien.

Verifiziert gegen DEV01: `NT Service\MSSQLSERVER` wird korrekt als `IsSysAdmin=True` erkannt,
obwohl `IS_SRVROLEMEMBER()` dafuer `0` liefert. Der umgekehrte Fall (nur ueber AD-Gruppe geerbt)
liess sich mangels Domaene in der Testumgebung nicht live nachstellen.

## [1.9.61.0] — 2026-08-05

### Fix (Ursache gefunden): `IS_SRVROLEMEMBER()` prueft EFFEKTIVE, nicht direkte Rollenmitgliedschaft

Das ist die eigentliche Ursache hinter "kein Fehler, Log sagt erfolgreich, trotzdem kein sysadmin"
auf SQL01 - und auch hinter allen vorherigen Fehlversuchen in dieser Reihe.

`IS_SRVROLEMEMBER('sysadmin', N'<Login>')` liefert die EFFEKTIVE Mitgliedschaft **inklusive
Vererbung ueber Windows-/AD-Gruppen**. Ist der Login Mitglied einer AD-Gruppe, die ihrerseits als
sysadmin-Login auf der Instanz eingetragen ist, liefert die Funktion bereits `1`, obwohl der Login
selbst NIE direkt in die Serverrolle aufgenommen wurde. Die bedingte Anweisung
`IF IS_SRVROLEMEMBER(...) = 0 ALTER SERVER ROLE ... ADD MEMBER` wurde dadurch uebersprungen -
ohne Fehler, ohne Effekt. Die in 1.9.60.0 ergaenzte Verifikation nutzte dieselbe Funktion und
bestaetigte den Trugschluss deshalb nur (`SELECT IS_SRVROLEMEMBER(...)` = 1, obwohl keine direkte
Mitgliedschaft bestand).

Die beiden Semantiken weichen nachweislich voneinander ab - gegen DEV01 in BEIDE Richtungen
reproduziert: `NT Service\MSSQLSERVER` ist direktes Mitglied von sysadmin
(`sys.server_role_members`), waehrend `IS_SRVROLEMEMBER()` dafuer `0` liefert.

Fix: sowohl die Bedingung als auch die Verifikation in `Invoke-sqmTempSysadminAction` pruefen
jetzt die DIREKTE Mitgliedschaft ueber `sys.server_role_members` (JOIN auf
`sys.server_principals`) statt `IS_SRVROLEMEMBER()`. Fuer "diesen Login temporaer in die Rolle
aufnehmen bzw. daraus entfernen" ist ausschliesslich die direkte Mitgliedschaft massgeblich -
eine ueber eine AD-Gruppe geerbte Berechtigung liesse sich per `DROP MEMBER` ohnehin nicht
entziehen. Als Nebeneffekt entfaellt die NULL-Sonderbehandlung: die neue Bedingung liefert immer
`0` oder `1`, nie `NULL`.

Verifiziert gegen DEV01: Grant -> direkte Mitgliedschaft 1, erneuter Grant (idempotent)
erfolgreich, Revoke -> 0, erneuter Revoke (idempotent) erfolgreich.

## [1.9.60.0] — 2026-08-05

### Fix: `Invoke-sqmTempSysadminAction` meldete Erfolg, obwohl die Rolle nie vergeben wurde

Auf SQL01 beobachtet: kein Fehler, der Revoke-Job wird angelegt, aber die Rolle war
danach nachweislich nicht vergeben. Ursache: die Grant-/Revoke-Anweisung ist bedingt (`IF
IS_SRVROLEMEMBER('$Role', N'$Login') = 0 ALTER SERVER ROLE ... ADD MEMBER ...`) -
`IS_SRVROLEMEMBER()` liefert laut Doku `NULL` statt `0`/`1`, wenn es Login oder Rolle nicht
eindeutig aufloesen kann (gegen DEV01 bestaetigt: liefert NULL fuer einen nicht auflösbaren
Login). `NULL = 0` ist in T-SQL weder wahr noch falsch, das IF wird dann STILLSCHWEIGEND
uebersprungen, ohne dass `ALTER SERVER ROLE` je laeuft und ohne dass eine Exception entsteht -
`Invoke-DbaQuery -EnableException` wirft nur bei echten SQL-Fehlern, ein uebersprungenes IF ist
kein Fehler. Der Code vertraute bisher ausschliesslich auf "keine Exception = Erfolg", genau das
Muster, das dieses Modul schon mehrfach eingeholt hat (siehe 1.9.43.0/1.9.44.0,
`Remove-DbaDatabase` bei `Invoke-sqmRestoreDatabase`).

Fix: nach der Grant-/Revoke-Anweisung wird `IS_SRVROLEMEMBER()` explizit nachgeprueft; weicht das
Ergebnis vom erwarteten Zustand ab (inkl. `NULL`), wirft die Funktion jetzt einen expliziten
Fehler mit der vermuteten Ursache, statt faelschlich Erfolg zu meldem. Regressionsgetestet gegen
DEV01 (normaler Grant+Revoke-Rundlauf funktioniert weiterhin unveraendert), NULL-Verhalten von
`IS_SRVROLEMEMBER()` fuer einen nicht aufloesbaren Login separat verifiziert.

## [1.9.59.0] — 2026-08-05

### Fix: sysadmin-Grant scheiterte trotz deaktivierter Policy - alle Server-Trigger statt nur eine Policy deaktivieren

Nachtrag zu 1.9.53.0/1.9.54.0: auf SQL01 manuell vorab deaktiviert getestet ("New
Login_Enforce Passwort Policy" aus, unser Code also gar nicht im Spiel) - der Grant scheiterte
trotzdem identisch am selben Trigger-Rollback. Damit war ausgeschlossen, dass es an unserer
`DisablePolicy`-Logik liegt: entweder eine ZWEITE, aktive Policy mit demselben Auswertungsmodus,
oder der Trigger-Mechanismus selbst - in beiden Faellen hilft das gezielte Deaktivieren einer
einzelnen benannten Policy nicht.

Gegen DEV01 mit einem synthetischen Test-Trigger (FOR ALTER_LOGIN, CREATE_LOGIN, ROLLBACK)
nachgestellt und verifiziert, dass ein Policy-unabhaengiger Trigger genau den gemeldeten Fehler
reproduziert ("The transaction ended in the trigger. The batch has been aborted." bzw. "Die
Transaktion endete mit dem Trigger.").

Fix: `Invoke-sqmTempSysadminAction` deaktiviert jetzt zusaetzlich (Default `-DisableServerTriggers
$true`) ALLE aktuell aktivierten serverweiten DDL-Trigger fuer die Dauer der Aktion und stellt in
einem finally-Block GENAU den vorherigen Zustand wieder her (kein pauschales "alle wieder an") -
unabhaengig davon, welche/wie viele Policies aktiv sind oder ob der Trigger CREATE LOGIN,
ALTER SERVER ROLE oder etwas anderes abfaengt. Die bisherige `DisablePolicy`-Logik bleibt als
zweite, unabhaengige Absicherung bestehen. Ein fehlgeschlagenes Wiederaktivieren eines Triggers
wird zusaetzlich als Eventlog-Fehler eskaliert (Governance-relevant).

### Neu: SQL-Logins UND `dbcreator`-Rolle zusaetzlich zu Windows-Logins/sysadmin

`Grant-sqmTemporarySysadmin`/`Invoke-sqmTempSysadminAction` unterstuetzten bisher ausschliesslich
Windows-/AD-Logins und ausschliesslich die sysadmin-Rolle. Neu:

- Neuer Parameter `-Role` ('sysadmin' Default, oder 'dbcreator') auf beiden Funktionen - die
  ALTER SERVER ROLE-Anweisung ist jetzt parametrisiert statt fest auf `[sysadmin]` verdrahtet.
- Bereits vorhandene SQL-Auth-Logins koennen jetzt ebenfalls temporaer eine Rolle erhalten (nicht
  nur Windows-/AD-Logins) - automatisches Anlegen bei Fehlen (`-CreateLoginIfMissing`) bleibt auf
  Windows-/AD-Logins beschraenkt (CREATE LOGIN ... FROM WINDOWS ergibt fuer SQL-Logins keinen
  Sinn ohne Kennwortvorgabe), mit klarer Fehlermeldung statt stillschweigendem Fehlschlag.
- Job-Namen enthalten jetzt die Rolle (`sqmTempDbcreator_...` statt nur `sqmTempSysadmin_...`),
  damit z.B. ein temporaeres sysadmin und ein temporaeres dbcreator fuer denselben Login
  nebeneinander bestehen koennen.

Verifiziert gegen DEV01: `-Role dbcreator` fuer einen bestehenden SQL-Login (`sqmTestLogin`) im
vollen Grant+Revoke-Rundlauf (inkl. Trigger-Deaktivierung/-Wiederherstellung), sowie
`Grant-sqmTemporarySysadmin` akzeptiert einen bloßen SQL-Loginnamen jetzt ohne den frueheren
Windows-Format-Fehler.

## [1.9.58.0] — 2026-08-05

### Fix: `Install.ps1` scheiterte unter PowerShell 5.1 beim Lesen des dbatools-Versions-Caps

Nachtrag zu 1.9.55.0: `Select-Object -ExpandProperty MaximumVersion` auf einem
`RequiredModules`-Eintrag (eine Hashtable) warf unter echtem `powershell.exe` 5.1 "Die
MaximumVersion-Eigenschaft kann nicht gefunden werden." - `-ExpandProperty` findet Hashtable-Keys
in Windows PowerShell 5.1 nicht (Adapter-Unterschied), waehrend derselbe Code unter PowerShell 7
klaglos durchlief. Genau die Art Bug, die beim Entwickeln/Testen unter `pwsh` unsichtbar bleibt -
der Import-Test des pre-push-Hooks laeuft zwar unter echtem PS 5.1, fuehrt `Install.ps1` selbst
aber nicht aus, daher ist das durchgerutscht.

Fix: direkter Punkt-Zugriff (`.MaximumVersion`) auf das per `Select-Object -First 1` gefilterte
Objekt statt `-ExpandProperty` - funktioniert in beiden PowerShell-Versionen. Gesamte
dbatools-Versionspruefung end-to-end unter echtem `powershell.exe` 5.1 (5.1.26100.8875)
nachgestellt und verifiziert (Cap-Ermittlung, installierte Version, PSGallery-Vergleich).

## [1.9.57.0] — 2026-08-05

### Neu: `DbatoolsSharePath`-Konfigurationsschluessel fuer die dbatools-Freigabe

Nachtrag zu 1.9.56.0: der Pfad zur Kunden-Freigabe mit der dbatools + dbatools.library-Baseline
wurde bisher implizit aus `-Source` hergeleitet (Geschwisterordner `Modules` neben `Tools`) -
funktioniert nur, wenn diese Ordnerkonvention exakt so vorliegt, und laesst sich nicht explizit
setzen/uebersteuern.

Neu: `Set-sqmConfig -DbatoolsSharePath '<Pfad>'` (neutraler Default `$null`, Kunden-Default
`<Freigabe>\SQLSources\Modules` - analog zum bereits vorhandenen
`SsrsInstallerPath`). `Install.ps1` Schritt 5b liest diesen Key jetzt vorrangig (direkt aus
`config.json`, da das Modul an dieser Stelle noch nicht importiert ist - dbatools muss zuerst da
sein) und faellt nur auf die bisherige Herleitung zurueck, wenn der Key noch nicht gesetzt ist.
Nach erfolgreichem Modulimport wird ein neu ermittelter Pfad automatisch in die Konfiguration
zurueckgeschrieben (Schritt 6a) - kuenftige Installationen und andere Modulfunktionen finden ihn
dann direkt ueber `Get-sqmConfig`, ohne ihn erneut herzuleiten.

Verifiziert: Default leer ausserhalb der Kundenumgebung, `Set-sqmConfig` persistiert korrekt nach
`config.json`, Wert bleibt nach einem frischen Modul-Reimport erhalten. Direktes
config.json-Parsing (Schluessel fehlt / ist `null` / ist gesetzt) fuer alle drei Faelle geprueft.

## [1.9.56.0] — 2026-08-05

### Fix: dbatools-Update in Kundenumgebungen von PSGallery auf Freigabelaufwerk-Sideload umgestellt

Nachtrag zu 1.9.55.0: der dortige PSGallery-basierte Versionscheck ist fuer beim Kunden gehostete
Instanzen (wie der betroffene Produktivserver) der falsche Weg - PSGallery ist auf einer abgeschotteten
Produktivinstanz nicht erreichbar. Unter `<SQLSources>\Modules` (Geschwisterordner von `Tools`,
wo `sqmSQLTool` selbst per UNC-Installation herkommt) liegt dort bereits ein vom Kunden gepflegtes,
fertiges Ordnerpaar `dbatools` + `dbatools.library` (das binaere Begleitmodul von dbatools 2.x).

Fix: Schritt 5b erkennt eine Kunden-Installation jetzt VOR dem PSGallery-Zweig (gleiche Erkennung
wie die bestehende Kunden-Konfiguration in Schritt 7 - die Erkennung wird jetzt einmalig
berechnet und in beiden Schritten wiederverwendet statt dupliziert). Ist der abgeleitete
`Modules`-Pfad relativ zu `-Source` vorhanden und enthaelt beide Ordner, werden `dbatools` und
`dbatools.library` per `robocopy /MIR` in den Ziel-Scope gespiegelt - PSGallery bleibt der Weg
fuer alle anderen (Nicht-Kunden-)Umgebungen. Pfad-Ableitung gegen die reale
`InstallSourcePath`-Konfiguration des betroffenen Servers verifiziert
(`\\<Freigabe>\SQLSources\Tools\sqmSQLTool-main` ->
`...\SQLSources\Modules`, exakter Treffer).

## [1.9.55.0] — 2026-08-05

### Neu: `Grant-sqmTemporarySysadmin` fragt standardmaessig nicht mehr interaktiv nach

`ConfirmImpact = 'High'` liess PowerShell bei jedem Aufruf automatisch die "Moechten Sie diesen
Vorgang ausfuehren?"-Rueckfrage einblenden (Default `$ConfirmPreference = 'High'`) - Reibung bei
ticketbasierten oder skriptgesteuerten Aufrufen (z.B. aus einer Automatisierung ohne interaktive
Session, wo die Abfrage schlicht haengen bleiben wuerde). `-TicketNumber` ist bereits der Nachweis
einer bewussten Entscheidung.

Fix: `$ConfirmPreference = 'None'` intern gesetzt - `ConfirmImpact = 'High'` bleibt als Metadatum
bestehen (weiterhin zurecht als hochriskante Aktion dokumentiert), aber es wird nicht mehr
automatisch nachgefragt. `-WhatIf` funktioniert unveraendert; wer die Rueckfrage bewusst will,
kann `-Confirm` explizit anhaengen. Verifiziert gegen DEV01: `-WhatIf` zeigt weiterhin die Absicht
ohne Aenderung, ein echter Aufruf ohne `-Confirm` laeuft ohne Prompt/Haengenbleiben durch.

### Neu: `Install.ps1` erkennt und aktualisiert veraltete dbatools-Installationen

Auf SQL01 stand seit 2022 unbemerkt dbatools 1.1.95 - mehrere Major-Versionen veraltet,
sehr wahrscheinlich Ursache fuer eine abweichende `Get-DbaPbmPolicy`-Rueckgabeform, die aeltere
Codepfade in `Set-sqmSqlPolicyState` nicht abdeckten. Die bisherige Pruefung war rein binaer
("Ordner vorhanden -> ok") und haette das nie aufgedeckt, unabhaengig davon wie alt die Version war.

Fix: Schritt 5b prueft jetzt zusaetzlich die installierte Version gegen die auf PSGallery neueste
verfuegbare (innerhalb des bestehenden `MaximumVersion`-Caps aus `RequiredModules`, liest also den
Cap direkt aus `sqmSQLTool.psd1` statt ihn zu duplizieren) und aktualisiert bei Rueckstand
automatisch. Ist PSGallery nicht erreichbar (typisch fuer eine abgeschottete Produktivinstanz),
wird die erkannte installierte Version als Warnung ausgegeben statt stillschweigend als "ok"
durchzugehen. Verifiziert (Versionserkennung + PSGallery-Vergleich) gegen die hier installierte
dbatools 2.8.2 - erkannte korrekt 2.8.4 als neuere verfuegbare Version.

## [1.9.54.0] — 2026-08-05

### Fix: `Invoke-sqmTempSysadminAction` - Fehlschlag der Policy-Deaktivierung war unsichtbar

Nachtrag zu 1.9.53.0: auf SQL01 (`DefaultPolicy` korrekt auf 'New Login_Enforce
Passwort Policy' gesetzt, passend zum dort per `sp_syspolicy_add_policy` angelegten Server/Login-
Facet und dem serverweiten `syspolicy_server_trigger FOR ALTER_LOGIN, CREATE_LOGIN` - `ALTER SERVER
ROLE ADD MEMBER` loest intern ebenfalls ein `ALTER_LOGIN`-Ereignis aus, der Trigger sollte also
weiterhin feuern) schlug der sysadmin-Grant trotz 1.9.53.0 weiterhin fehl.

`Set-sqmSqlPolicyState -State Disable` wurde bisher mit `-ContinueOnError` aufgerufen: schlaegt das
Deaktivieren selbst fehl (z.B. Berechtigung, dbatools/SMO-Eigenheit), wurde das bisher komplett
stillschweigend uebersprungen - kein Log-Eintrag, keine Warnung. Der anschliessende sysadmin-Grant
lief dann gegen die weiterhin aktive Policy und scheiterte am selben Trigger-Rollback wie ganz ohne
Deaktivierungsversuch, ohne dass aus dem Log je erkennbar war, WARUM die Deaktivierung nicht griff.

Fix: der Rueckgabewert von `Set-sqmSqlPolicyState` wird jetzt in jedem Fall ausgewertet - bei
Status ungleich 'Success' wird eine WARNUNG mit der eigentlichen Fehlermeldung geloggt, bevor der
Grant/Revoke-Versuch trotzdem weiterlaeuft. Regressionstest (Grant + Revoke Rundlauf) erneut gegen
DEV01 verifiziert.

## [1.9.53.0] — 2026-08-05

### Fix: `Invoke-sqmTempSysadminAction` scheiterte auf Instanzen mit "On Change: Prevent"-PBM-Policy an ALTER SERVER ROLE

Auf einem Kunden-Produktivserver schlug `Grant-sqmTemporarySysadmin` fehl mit "The transaction
ended in the trigger. The batch has been aborted." - Ursache: der eingebaute
`syspolicy_server_trigger` (Policy-Based Management) fing die `ALTER SERVER ROLE [sysadmin] ADD
MEMBER`-Anweisung ab und rollte sie zurueck, weil dort eine Policy mit Auswertungsmodus
"On Change: Prevent" aktiv ist. Kein Kennwortrichtlinien-Thema (der betroffene Login ist ohnehin
ein Windows-/AD-Login, fuer den SQL Server gar keine Kennwortrichtlinie fuehrt) - dieser
serverweite Trigger kann JEDE `DDL_SERVER_LEVEL_EVENTS`-Anweisung abfangen.

Der Bug: die vorhandene Policy-Deaktivierung (`DefaultPolicy` via `Set-sqmSqlPolicyState`) war nur
um das optionale `CREATE LOGIN` gelegt, nicht um `ALTER SERVER ROLE ADD/DROP MEMBER` oder
`DROP LOGIN` - also nicht um die eigentliche sysadmin-Vergabe/-Entziehung selbst. Schwerwiegender
als der Grant-Fehlschlag: der automatische Revoke-Job Tage spaeter waere auf einer solchen Instanz
genauso gescheitert und haette sich (Job wird bei Fehler bewusst NICHT geloescht) nicht selbst
entfernt - der Login waere unbefristet sysadmin geblieben.

Fix: die Policy-Deaktivierung umschliesst jetzt die GESAMTE Grant-/Revoke-Aktion (Login-Anlage +
Rollenaenderung + optionales Login-Entfernen), garantiert wieder aktiviert per `finally` auch bei
Fehlern. Regressionstest (Grant + Revoke Rundlauf) gegen DEV01 verifiziert - DEV01 hat selbst keine
PBM-Policy konfiguriert, das eigentliche Trigger-Szenario liess sich also nur indirekt bestaetigen
(Root Cause + Fix-Scope, nicht der volle Fehlerfall selbst).

## [1.9.52.0] — 2026-08-05

### Neu: `Get-sqmLoginSettings` mit sysadmin-Mitgliedschaft und Sicherheitsampel (RiskLevel/RiskIcon)

Bisher zeigte der Report nur die rohen Kennwort-Einstellungen, ohne einzuordnen, wie kritisch eine
Abweichung tatsaechlich ist - ein deaktivierter Kennwortablauf bei einem sysadmin-Login ist ein
ganz anderes Risiko als bei einem eingeschraenkten Konto.

Neu: `IsSysAdmin` (Mitgliedschaft in der festen Serverrolle sysadmin, via `sys.server_role_members`
+ `sys.server_principals` - gilt fuer SQL- UND Windows-Logins/-Gruppen gleichermassen) sowie ein
daraus abgeleitetes `RiskLevel` ('Critical' / 'Warning' / 'OK' / 'N/A') mit kompaktem `RiskIcon`
(🔴/🟡/🟢/⚪) fuer eine schnelle visuelle Einordnung, wenn Text in der Tabelle/dem Report zu lang
wird: Kennwort-Richtlinie oder -Ablauf deaktiviert bei einem sysadmin-Login ist Critical, beim
Nicht-sysadmin nur Warning, ohne Abweichung OK. Gilt nur fuer SQL-Logins - bei Windows-Logins/
-Gruppen greift die Kennwortrichtlinie von AD statt SQL Server, dort N/A statt eines falschen
Befundes (unabhaengig von deren sysadmin-Mitgliedschaft, die durchaus haeufig ist, z.B. die
SQL-Dienstkonten selbst).

Gegen DEV01 verifiziert: `dev`/`sa` (sysadmin, Policy+Expiration aus) → Critical, `sqmTestLogin`
(kein sysadmin, gleiche Einstellungen) → Warning, alle Windows-Logins/-Gruppen (inkl. sysadmin-
Mitgliedern wie den SQL-Dienstkonten) → N/A statt Fehlklassifikation.

## [1.9.51.0] — 2026-08-05

### Fix: `Start-sqmToolGui.cmd` - fragilen zweiten Elevation-Hop entfernt

Nachtrag zu 1.9.50.0: auf DEV03 direkt aus einer bereits elevated Shell gestartet lief
`Start-sqmToolGui.ps1` (`powershell -File ...`) einwandfrei durch - der UAC-Doppelklick-Weg
brach aber weiterhin kommentarlos ab. Eingrenzung damit auf die Elevation-Kette selbst: der
bisherige Weg elevierte `cmd.exe` (`Start-Process cmd.exe -ArgumentList '/c "..."' -Verb RunAs`),
das dann `Start-sqmToolGui.cmd` von vorn komplett neu durchlief (zweiter `net session`-Check,
dann erst der eigentliche `powershell -File`-Aufruf) - irgendwo in diesem zweiten Hop brach es ab,
ohne dass unsere eigene Fehlerbehandlung in `Start-sqmToolGui.ps1` je erreicht wurde (die griff ja
erst NACH diesem Hop).

Fix: `powershell.exe` wird jetzt direkt elevated (`Start-Process powershell.exe -ArgumentList
'... -File "..."' -Verb RunAs`), nicht mehr ueber ein sich selbst neu aufrufendes `cmd.exe`. Der
elevated Pfad ist damit strukturell identisch zu dem bereits erfolgreich getesteten manuellen
Aufruf aus einer elevated Shell - nur die Elevation selbst kommt jetzt per UAC statt manuell.

## [1.9.50.0] — 2026-08-05

### Fix: `Start-sqmToolGui.cmd` konnte auf DEV03 nach dem UAC-"Zulassen" kommentarlos beenden

Funktionierte in der Produktionsumgebung, auf DEV03 dagegen: UAC-Abfrage erscheint, kurzes
Fensteraufblitzen, dann nichts mehr - ohne Fehlermeldung. Ursache liess sich von hier aus nicht
live nachstellen (kein interaktiver Desktop-Zugriff, eigene Tool-Sessions laufen nicht elevated),
aber der bisherige Code hatte eine bekannte Luecke: das `try { Import-Module ...; Show-sqmToolGui }
catch {...}` in der alten `-Command`-Zeile faengt zuverlaessig nur SYNCHRONE Fehler ab (Modul fehlt,
Fehler waehrend des GUI-Aufbaus vor `ShowDialog()`). Eine Ausnahme, die dagegen WAEHREND der
`ShowDialog()`-Message-Loop auftritt (z.B. in einem Event-Handler beim Befuellen der Parameterfelder),
erreicht dieses `catch` nicht zuverlaessig - unter `powershell.exe` als WinForms-Host greift dafuer
.NETs eigene Unhandled-Exception-Policy fuer den UI-Thread, die den Prozess je nach Konfiguration
kommentarlos beenden kann, ohne dass die Ausnahme je den aufrufenden try/catch erreicht. Das erklaert
genau das beobachtete Bild: kurzes Aufblitzen, dann Ende, keine Fehlermeldung.

Fix: Die Startlogik ist jetzt in einer eigenen `Start-sqmToolGui.ps1` (liegt neben dem `.cmd`,
wird von `Install.ps1` mit ausgeliefert) statt als gequoteter `-Command`-Einzeiler. Sie setzt
`[Application]::SetUnhandledExceptionMode('CatchException')` + einen `ThreadException`-Handler,
damit auch asynchrone GUI-Ausnahmen sicher abgefangen werden - jeder Fehler (synchron oder aus der
Message-Loop) wird jetzt nach `%ProgramData%\sqmSQLTool\gui-launch.log` geschrieben UND als
MessageBox angezeigt, statt den Prozess wortlos zu beenden. `-WindowStyle Minimized` vorerst auf
`Normal` zurueckgesetzt (ein sichtbares Fenster ist beim Verifizieren dieses Fixes wichtiger als das
AV/EDR-Argument fuer ein verstecktes Fenster) - kann zurueckgestellt werden, sobald bestaetigt ist,
dass das Problem behoben ist.

## [1.9.49.0] — 2026-08-05

### `Show-sqmToolGui` vergroessert - mehr Platz fuer die Hilfe-Anzeige

Der Help-Button schreibt `Get-Help -Full` in dasselbe "Output"-Panel wie die
Kommando-Ausgabe (unterste Zeile des rechten TableLayoutPanel) - bei der bisherigen
Fenstergroesse (1150x720) und dem 55/45-Split zugunsten von "Parameters" blieb dafuer
wenig Raum, obwohl Bildschirmaufloesungen heute deutlich mehr hergeben.

Standardgroesse von 1150x720 auf 1400x900 erhoeht (Minimum 900x560 -> 1000x650), und der
Hoehen-Split der unteren beiden Prozent-Zeilen von 55% Parameters / 45% Output auf 40%/60%
zugunsten von Output gedreht - die Parameter-Liste bleibt ohnehin scrollbar (`paramPanel.AutoScroll`)
und braucht selten mehr als eine Handvoll Zeilen, waehrend `Get-Help -Full`-Text schnell laenger wird.

## [1.9.48.0] — 2026-08-05

### Neu: eigenes Icon fuer die Startmenue-Verknuepfung der GUI

`Assets\sqmSQLTool.ico` (neu, 16/32/48/256px, PNG-in-ICO) - ein einfaches, im Marken-Farbschema
von powershelldba.de gehaltenes Datenbank-Zylinder-Symbol (dunkles Navy-Badge, Akzentblau
`#2e86c1`/`#5dade2`) statt des Standard-`.cmd`-Icons. `Install.ps1` kopiert die Datei bei einer
`AllUsers`-Installation zusammen mit dem Launcher nach `C:\Program Files\sqmSQLTool` und setzt
sie als `IconLocation` der Startmenue-Verknuepfung. `Assets\` ist vom robocopy-Modul-Payload
(Schritt 4) ausgenommen - die Datei wird gezielt fuer den Launcher kopiert, nicht als Modulinhalt.

Kein automatisches Anheften an Start: der fruehere Trick (`FolderItem.InvokeVerb('pintostartscreen')`
ueber `Shell.Application`) wurde von Microsoft fuer Desktop-Verknuepfungen seit Windows 10 2004 /
Windows 11 entfernt und liefe hier nur als stiller No-Op, ohne unterstuetzte Ersatz-API. Install.ps1
gibt daher nur einen Hinweis auf den einmaligen manuellen Schritt aus (Rechtsklick > "An Start
anheften"), statt eine Automatisierung vorzutaeuschen, die auf dieser OS-Version nichts bewirkt.

## [1.9.47.0] — 2026-08-05

### Neu: `Get-sqmLoginSettings` zeigt jetzt Kennwort-Richtlinie, Kennwortablauf und "Kennwort muss geaendert werden"

Bisher fehlten in der Ausgabe die Kennwort-bezogenen Einstellungen eines SQL-Logins
komplett - man musste dafuer separat `sys.sql_logins`/`LOGINPROPERTY()` abfragen.

Neu (per LEFT JOIN `sys.sql_logins` + `LOGINPROPERTY()`, zusaetzlich zu den bisherigen
Spalten): `PasswordPolicyEnforced` (CHECK_POLICY), `PasswordExpirationEnforced`
(CHECK_EXPIRATION), `PasswordExpired` (Kennwort aktuell abgelaufen), `MustChangePassword`
("Benutzer muss Kennwort bei naechster Anmeldung aendern") und `DaysUntilExpiration`.
Bei Windows-Logins/-Gruppen sind diese Felder `$null` (kein `sys.sql_logins`-Eintrag,
Kennwortrichtlinie liegt dort bei AD) - `Invoke-DbaQuery` liefert das ohne `-As PSObject`
als `[DBNull]`, nicht als PowerShell-`$null`; ein direktes `[bool]`-Cast waere daher auf
einen `[DBNull]`-Wert gelaufen und mit einer Ausnahme gescheitert. Gegen DEV01 verifiziert:
SQL-Logins liefern die echten Werte, Windows-Logins bleiben leer statt zu fehlern.

## [1.9.46.0] — 2026-08-05

### Neu: Doppelklick-Start fuer `Show-sqmToolGui` (elevated) + AllUsers-Startmenue-Eintrag

Bisher musste die GUI manuell in einer PowerShell-Session gestartet werden
(`Import-Module sqmSQLTool; Show-sqmToolGui`). Viele der darueber aufrufbaren Funktionen
(`Invoke-sqmNtfsSetup`, Eventlog-Quellen, SQL-Agent-Jobs) aendern lokale Systemzustaende
und brauchen dafuer Adminrechte - ein einfacher Doppelklick ohne Elevation waere nur
eingeschraenkt nutzbar gewesen.

Neu: `Start-sqmToolGui.cmd` (Repo-Root, analog zu `Install.cmd`) prueft `net session` und
relauncht sich bei Bedarf per UAC selbst elevated, startet dann `Show-sqmToolGui` in einem
minimierten PowerShell-Fenster (bewusst `-WindowStyle Minimized` statt `Hidden` - ein
komplett verstecktes PowerShell-Fenster ist ein klassisches AV/EDR-Alarmsignal auf
ueberwachten SQL-Servern). Schlaegt der Modul-Import fehl, zeigt eine MessageBox den
Fehler statt wortlos im minimierten Fenster zu verschwinden.

`Install.ps1` kopiert den Launcher bei einer `AllUsers`-Installation zusaetzlich nach
`C:\Program Files\sqmSQLTool\Start-sqmToolGui.cmd` (bewusst ausserhalb des per
`robocopy /PURGE` verwalteten Modul-Zielordners) und legt eine AllUsers-Startmenue-
Verknuepfung `sqmSQLTool GUI.lnk` an - nicht fatal, falls das fehlschlaegt (die GUI bleibt
weiterhin manuell startbar).

## [1.9.45.0] — 2026-08-04

### Fix: `Invoke-sqmUserDatabaseBackup` legte ein neues Backupverzeichnis an, konnte aber danach nicht hineinschreiben

Zeigte die Server-Eigenschaft `BackupDirectory` auf einen noch nicht existierenden Pfad (z.B. nach
einer Umstellung waehrend eines Instanz-Setups, ohne dass fuer den neuen Pfad je `Invoke-sqmNtfsSetup`
gelaufen ist), legte `New-Item` das Verzeichnis zwar erfolgreich unter der aufrufenden Identitaet an
- ein neu angelegter Ordner erbt NTFS-Rechte aber nur, wenn ein Vorfahre bereits eine vererbbare ACE
fuer das SQL-Dienstkonto hat. `BACKUP DATABASE` laeuft dagegen als SQL-Dienstkonto und scheiterte
danach mit "Cannot open backup device ... Operating system error 5(Access is denied.)", obwohl das
Verzeichnis sichtbar vorhanden war.

Fix: Nach dem Anlegen eines neuen Backupverzeichnisses vergibt die Funktion jetzt automatisch
`Modify`-Rechte fuer das/die SQL-Dienstkonto(s) auf diesem Verzeichnis (ueber `Invoke-sqmNtfsSetup
-Directory $BackupPath -Permission Modify -SkipBackup`), bevor der eigentliche Backup-Lauf startet.
Schlaegt das Setzen der Rechte selbst fehl (z.B. Dienstkonto nicht ermittelbar), wird das nur als
Warnung geloggt - das Backup wird trotzdem versucht und liefert im Fehlerfall die eigentliche
SQL-Fehlermeldung.

### Fix: `Show-sqmToolGui` forderte bei Funktionen mit mehreren Parameter-Sets alle sich gegenseitig ausschliessenden Pflichtparameter gleichzeitig

Bei `Invoke-sqmRestoreDatabase` z.B. ist `-BackupFile` nur im Parameter-Set `SingleFile` und
`-BackupFiles` nur im Set `Sequence` Mandatory - beides sind Alternativen, nicht zwei zusaetzliche
Pflichtfelder. Die bisherige Pruefung vor `Run` markierte einen Parameter aber bereits als Pflichtfeld,
sobald IRGENDEINES seiner `ParameterAttribute`-Objekte `Mandatory = $true` gesetzt hatte - unabhaengig
vom Parameter-Set. Dadurch verlangte der Dialog `-BackupFile` UND `-BackupFiles` gleichzeitig ausgefuellt,
obwohl `Invoke-sqmRestoreDatabase` bei beiden gesetzt sofort mit "Parameter set cannot be resolved"
fehlgeschlagen waere - der Restore liess sich ueber die GUI faktisch nie starten.

Fix: Die Validierung nutzt jetzt `Command.ParameterSets` und laesst `Run` zu, sobald FUER MINDESTENS
EIN Parameter-Set alle seine Pflichtparameter ausgefuellt sind (genau wie PowerShell selbst beim
Binden entscheidet), statt die Vereinigung aller Pflichtparameter ueber alle Sets hinweg zu verlangen.
Die Hinweis-Meldung bei fehlenden Angaben zeigt bei mehreren Parameter-Sets jede noch unvollstaendige
Kombination einzeln an, damit klar ist, dass EINE davon ausreicht.

## [1.9.44.0] — 2026-08-04

### Fix: `Invoke-sqmRestoreDatabase` meldete einen fehlgeschlagenen Secondary-Drop faelschlich als Erfolg

Nachtrag zu 1.9.43.0: In einem realen AG-Restore (SQL01/SQL02, Datenbank
`AlwaysOnTest`) lief der Secondary-Drop zwar an, `Remove-DbaDatabase` scheiterte dabei aber mit
"Cannot drop the database 'AlwaysOnTest', because it does not exist or you do not have
permission." - ohne eine Exception zu werfen, auch nicht mit `-EnableException`. `Remove-DbaDatabase`
faengt einen fehlgeschlagenen Drop pro Datenbank intern ab und packt den rohen SQL-Fehlertext
lediglich in die `Status`-Eigenschaft des Rueckgabeobjekts. Der bisherige Code werteten diesen
Rueckgabewert nicht aus und meldete "RemoveFromSecondary: Success", obwohl der Drop nachweislich
fehlgeschlagen war.

Zusaetzlich verwendete die vorausgehende Existenzpruefung eine von dbatools ueber die
PowerShell-Session hinweg gecachte SMO-Verbindung (`Connect-DbaInstance` ohne
`-NonPooledConnection`): deren `.Databases`-Collection kann den Stand von vor dem eigentlichen Drop
zeigen, selbst wenn sich die Datenbank auf dem Server laengst geaendert hat.

Fix: `Connect-DbaInstance` fuer die Existenzpruefung nutzt jetzt `-NonPooledConnection` fuer eine
frische Sicht. Der Rueckgabewert von `Remove-DbaDatabase` wird ausgewertet: `Status -eq 'Dropped'`
gilt als Erfolg, `Status -match 'does not exist'` gilt als bereits erreichtes Ziel (Datenbank ist
weg, kein Fehler), jeder andere Status (z.B. ein echtes Berechtigungsproblem) wird als `Failed`
gemeldet statt verschluckt zu werden.

## [1.9.43.0] — 2026-08-04

### Fix: `Invoke-sqmRestoreDatabase` liess bei AG-Restore stale Datenbank auf Secondary zurueck

Der Secondary-Cleanup-Schritt (nach `Remove-DbaAgDatabase` auf dem Primary) pruefte vor dem
`Remove-DbaDatabase`-Aufruf zusaetzlich `.IsAccessible` der Datenbank auf dem sekundaeren Knoten.
Nach dem Entfernen aus der AG liegt die dort verbleibende Kopie aber typischerweise im Status
RESTORING - `IsAccessible` ist dann `$false`, obwohl die Datenbank sehr wohl existiert. Der Code
interpretierte das faelschlich als "nicht vorhanden" und uebersprang den Drop komplett (inklusive
irrefuehrender VERBOSE-Meldung). Beim anschliessenden Wiedereinfuegen in die AG
(`Add-DbaAgDatabase -SeedingMode Automatic`) schlug das Seeding dadurch mit
"Database With Name Already Exists" fehl - die Secondaries blieben ohne die neu restaurierte
Datenbank zurueck, obwohl `RejoinAG` scheinbar der einzige fehlgeschlagene Schritt war.

Fix: Existenzpruefung auf dem Secondary vor dem Drop prueft nur noch, ob die Datenbank ueberhaupt
vorhanden ist (`$secondaryServer.Databases[$finalDbName]`), nicht mehr zusaetzlich `IsAccessible`.

## [1.9.42.0] — 2026-08-03

### Fix: `Invoke-sqmMonitoringKey` schrieb/las den falschen Registry-Pfad

Die Quelldatei war auf `HKLM:\<RegistryBase>\dtcSoftware\sqmSQLTool` zurueckgefallen, obwohl die
reale System-Center-Konvention beim Kunden `HKLM:\SYSTEM\<Kunde>\Systemcenter` lautet, mit den Werten
`SQL` (0/1/2 - None/Standard/Full, kundenabhaengig und manuell zu setzen) und
`SQLFreeSpaceVersion` (Standard/Cluster, per `-AutoDetectSQLFreeSpaceVersion` ueber die
AG-Zugehoerigkeit automatisch erkennbar) direkt unter diesem Schluessel. Die gebaute/verteilte
Kopie in `bin/Public` hatte weiterhin den richtigen Pfad - nur die Quelle war betroffen.

Fix: `$regSubKey` wieder auf `$RegistryBase\<Kunde>\SystemCenter` gesetzt. Neuer Pester-Test
(`Invoke-sqmMonitoringKey.Tests.ps1`, komplett gemockt) haelt den Pfad fest und schlaegt
nachweislich fehl, sobald der alte `dtcSoftware\sqmSQLTool`-Pfad zurueckkommt.

## [1.9.41.0] — 2026-08-03

### Fix: CI-Testfehler bei `Repair-sqmServerName` (Write-Error unter $ErrorActionPreference='Stop')

Der GitHub-Actions-Job "Import & Pester (PowerShell 7)" schlug bei `Repair-sqmServerName.Tests.ps1`
fehl: `pwsh`-Steps in GitHub Actions laufen mit `$ErrorActionPreference = 'Stop'`. Die Catch-Bloecke
riefen `Write-Error` ohne eigenes `-ErrorAction` auf - unter geerbtem `Stop` wurde daraus ein
TERMINIERENDER Fehler statt einer reinen Meldung. Im inneren Catch (sp_addserver-Fehlschlag) brach
das die Ausfuehrung ab, bevor `return $result` erreicht wurde; der Fehler wanderte in den aeusseren
Catch, dessen eigener `Write-Error`-Aufruf dann komplett unbehandelt aus der Funktion entkam - der
Test scheiterte nicht an der Assertion, sondern weil `Repair-sqmServerName` selbst eine Exception
warf, statt wie dokumentiert ein Ergebnisobjekt mit `Status = 'Error'` zurueckzugeben. Lokal (ohne
`Stop`-Preference) blieb das unbemerkt, weil `Write-Error` dort nur eine nicht-terminierende Meldung
schreibt.

Fix: Alle betroffenen `Write-Error`-Aufrufe (`Repair-sqmServerName`, sowie `Get-sqmSsasDeploymentMode`
und `Set-sqmSsasDeploymentMode` mit demselben Muster) bekommen jetzt explizit `-ErrorAction Continue`,
damit sie unabhaengig von der geerbten Preference des Aufrufers immer nur melden statt abzubrechen -
mit `$ErrorActionPreference = 'Stop'` reproduziert und verifiziert, komplette Testsuite (202 Tests)
weiterhin gruen.

## [1.9.40.0] — 2026-08-03

### Fix: `Invoke-sqmSplunkConfiguration` meldete "neu gestartet", obwohl der Neustart fehlgeschlagen war

Praxisfall auf `HLB1W01AWSA0087`: `Restart-Service -Name SplunkForwarder -Force` warf "Cannot stop
SplunkForwarder service", der Dienst blieb danach im Status `Stopped`. Im Log stand trotzdem
"Dienst 'SplunkForwarder' neu gestartet." und das Endergebnis meldete `Status = Success` - weil
`Restart-Service` ohne `-ErrorAction Stop` aufgerufen wurde und `_sqmSplunk_LocalCore` mit
`$ErrorActionPreference = 'Continue'` laeuft: der nicht-terminierende Fehler landete nie im
`catch`-Block, die Ausfuehrung lief einfach zur naechsten Zeile durch.

Fix: `Restart-Service` bekommt jetzt `-ErrorAction Stop`, damit ein fehlgeschlagener Stop-Schritt
tatsaechlich im `catch` ankommt und korrekt als Fehler geloggt wird. Zusaetzlich versucht die
Funktion in diesem Fall, den Dienst per `Start-Service` nachzustarten - `Restart-Service` kann ihn
bereits gestoppt haben, bevor der Fehler auftrat, und ohne Nachstart-Versuch waere er stehen
geblieben, obwohl er vorher lief.

## [1.9.39.0] — 2026-08-03

### Fix: `Invoke-sqmSplunkConfiguration` liess veraltete Pfade nach SQL-Versionswechsel im Environment stehen

Die Funktion hat gesetzte `MSSQLn_Log`-Variablen grundsaetzlich nie ueberschrieben. Wurde eine
Instanz auf eine neue SQL-Version aktualisiert (z.B. neues ErrorLog-Verzeichnis wie
`MSSQL16.MSSQLSERVER` statt `MSSQL15.MSSQLSERVER`) oder komplett neu installiert, blieb der alte,
nicht mehr existierende Pfad in der Umgebungsvariable stehen - Splunk ueberwachte damit dauerhaft
einen toten Pfad und meldete Fehlalarme.

Fix: Vor dem "nicht ueberschreiben" wird jetzt geprueft, ob der gespeicherte Pfad noch existiert
(`Test-Path`). Existiert er nicht mehr, gilt die Variable als veraltet und wird mit dem aktuell
ermittelten ErrorLog-Pfad der Instanz aktualisiert - eine noch gueltige, unveraenderte Variable
wird weiterhin nicht angefasst. Zusaetzlich werden `MSSQLn_Log`-Variablen entfernt, deren Ordinalzahl
groesser ist als die Anzahl aktuell installierter Instanzen (verwaist, z.B. nach Deinstallation
statt In-Place-Upgrade einer Instanz). Die Instanznamen werden vor der Nummerierung sortiert, damit
die Ordinalzahl bei unveraendertem Instanzbestand stabil bleibt. `-Mode Test` meldet veraltete und
verwaiste Variablen jetzt ebenfalls, ohne etwas zu aendern.

## [1.9.38.0] — 2026-08-03

### Neu: `Repair-sqmServerName`

Nach einer Windows-Hostname-/FQDN-Aenderung (Umbenennung, VM-Klon, Rechenzentrums-Umzug) meldet
Windows sofort den neuen Namen, waehrend SQL Server den ALTEN Namen weiter als "lokalen Server"
in `sys.servers` fuehrt (`@@SERVERNAME` / `SERVERPROPERTY('ServerName')`). Der Drift faellt oft
erst auf, wenn Replikation, Linked-Server-Loopbacks, SSRS oder Zertifikate mit dem falschen Namen
fehlschlagen - bislang gab es dafuer keine sqmSQLTool-Funktion.

Die neue Funktion vergleicht den registrierten Namen mit dem aus `MachineName`/`InstanceName`
berechneten Soll-Namen und korrigiert ihn per `sp_dropserver`/`sp_addserver`. Vor der Aenderung
prueft sie Failover-Cluster-Mitgliedschaft (`IsClustered`), AlwaysOn-AG-Mitgliedschaft
(`sys.availability_replicas`) und Replikationsrollen (`sys.databases`: Distributor/Publisher/
Subscriber) - in all diesen Faellen haengen andere Objekte am alten Namen, deshalb wird ohne
`-Force` abgebrochen (Status `Blocked`). Unterstuetzt `-WhatIf`; weist nach erfolgreicher
Aenderung darauf hin, dass ein Dienst-Neustart noetig ist, bis `@@SERVERNAME` den neuen Wert
liefert (kein automatischer Neustart).

## [1.9.37.0] — 2026-08-03

### Fix: `Set-sqmSsasDeploymentMode` schlug mit "Invalid query" fehl bei `-InstanceName` im SSMS-Format

Wurde die Instanz wie in SSMS ueblich als `"Server\Instanz"` angegeben (z. B. `HLESDSQL001\APSM`,
per Copy-Paste aus der Verbindungsleiste), baute die Funktion daraus den Dienstnamen
`MSOLAP$HLESDSQL001\APSM` und damit die WQL-Abfrage `SELECT * FROM Win32_Service WHERE
Name='MSOLAP$HLESDSQL001\APSM'`. Der Backslash ist in WQL-String-Literalen ein Escape-Zeichen -
`\A` ist keine gueltige Escape-Sequenz, `Get-CimInstance` bricht deshalb mit "Invalid query" ab.

Fix: Ein Server-Praefix vor dem letzten Backslash wird jetzt automatisch entfernt, es zaehlt nur
der Instanzname dahinter (Windows-Dienstnamen enthalten ohnehin nie den Servernamen).

### Neu: `Get-sqmSsasDeploymentMode`

Rein lesendes Gegenstueck zu `Set-sqmSsasDeploymentMode` - liefert den aktuellen `DeploymentMode`
(Multidimensional/Tabular/SharePoint) einer SSAS-Instanz aus `msmdsrv.ini`, ohne etwas zu aendern.
Akzeptiert ebenfalls `"Server\Instanz"` als `-InstanceName`.

## [1.9.36.0] — 2026-08-03

### Fix: `Invoke-sqmRestoreTest` fragte immer nach `-DatabaseName`, auch wenn `-BackupFile` schon angegeben war

`-DatabaseName` war unbedingt `Mandatory = $true` - PowerShell fragte den Namen deshalb immer
interaktiv ab, selbst wenn `-BackupFile` bereits mitgegeben war und der Name damit laengst im
Backup selbst steht. `Invoke-sqmRestoreDatabase` loest genau diesen Fall schon immer selbst (per
`RESTORE HEADERONLY`), `Invoke-sqmRestoreTest` hatte diese Angleichung nie bekommen.

Fix: `-DatabaseName` ist jetzt nur noch dann erforderlich, wenn `-BackupFile` FEHLT - dort dient
der Name als Suchschluessel fuer die msdb-Sicherungshistorie (`Get-DbaDbBackupHistory`) und es
gibt keinen anderen Weg, das passende Backup zu finden. Ist `-BackupFile` gegeben, wird der Name
bei Bedarf automatisch aus dem Backup-Header gelesen (`RESTORE HEADERONLY`), analog zu
`Invoke-sqmRestoreDatabase`. Fehlen sowohl `-DatabaseName` als auch `-BackupFile`, wird das jetzt
als klare Ablehnung (`Status = 'Rejected'`) gemeldet, bevor ueberhaupt eine Verbindung aufgebaut
wird - statt PowerShell interaktiv nach dem Parameter fragen zu lassen.

## [1.9.35.0] — 2026-08-03

### Fix: `Invoke-sqmRestoreDatabase` protokollierte "Restore erfolgreich", ohne dass ueberhaupt restored wurde

Vorfall auf `SQL01` (AG `AG01`, Restore aus `F:\Transfer\*.bak`): das
Log zeigte fuer alle vier Laeufe (OrderDB, custom, SalesDB, OrderDB) durchgehend "Success" - inklusive
"Restore von ... erfolgreich" und "erfolgreich in AG aufgenommen". Eine Gegenprobe direkt in SQL
Server (`msdb.dbo.restorehistory`, letzter Eintrag pro Datenbank ueber `ROW_NUMBER() OVER
(PARTITION BY d.Name ORDER BY r.restore_date DESC)`) zeigte aber: das `restore_date` war eine
Woche alt - es hatte an diesem Tag ueberhaupt keinen tatsaechlichen `RESTORE`-Befehl gegeben. Die
Datenbanken blieben ausserdem im Modus RESTRICTED_USER stehen.

Drei zusammenhaengende Bugs im selben Codepfad, die sich gegenseitig verdeckt haben:

1. **AG-Erkennung wirkungslos.** Die Bedingung vor `Remove-DbaAgDatabase` pruefte
   `if (-not $agDbCheck)` - eine Variable, die seit dem Refactoring in 1.9.27.0 (Abloesung durch
   `Get-sqmDatabaseAgMembership`/`$agMembership`) nirgends mehr zugewiesen wurde und damit immer
   `$null` war. Die Bedingung war folglich IMMER wahr, `Remove-DbaAgDatabase` lief nie - die
   Datenbanken blieben aller Wahrscheinlichkeit nach die ganze Zeit ueber live Mitglied der AG.
   Fix: `$agDbCheck` durch `$agMembership.IsAgDatabase` (die tatsaechlich zu Laufbeginn ermittelte
   Live-Mitgliedschaft) ersetzt.

2. **Der eigentliche `RESTORE`-Befehl wurde von SQL Server mutmasslich abgelehnt** - mit exakt dem
   seit 1.9.27.0 bekannten Fehler "RESTORE cannot operate on database ... because it is configured
   for database mirroring or has joined an availability group", weil die Datenbank wegen Bug 1
   noch in der AG steckte.

3. **Diese Ablehnung wurde vom Code nie bemerkt**, weil praktisch KEIN verschachtelter
   dbatools-Aufruf in dieser Funktion `-EnableException` gesetzt hatte (nur `-ErrorAction Stop`).
   dbatools-Funktionen (PSFramework `Stop-Function`) melden interne Ablehnungen ohne
   `-EnableException` per Default nur als Warning und geben `$null` zurueck - OHNE eine
   terminierende Exception zu werfen. `-ErrorAction Stop` allein greift dabei nicht, weil kein
   reguraerer PowerShell-Fehlerdatensatz entsteht. Das eigene try/catch um `Restore-DbaDatabase`
   sah dadurch nie einen Fehler, protokollierte "Restore erfolgreich" und liess `$restoreSucceeded`
   auf `$true` stehen - obwohl `$restoreResult` in Wahrheit leer war. Alle nachfolgenden Schritte
   (User-Import, Orphan-Repair, Owner setzen, AG-Rejoin) liefen anschliessend anstandslos gegen die
   UNVERAENDERTE Alt-Datenbank durch, da sie selbst keine RESTORE-spezifische Sperre verletzen -
   der Fehlschlag blieb dadurch komplett unsichtbar. Das RESTRICTED_USER blieb vermutlich Rest
   eines frueheren, echten Restore-Versuchs (der Backup-Quelle in genau diesem Modus, siehe unten)
   liegen und wurde nie zurueckgesetzt, weil ja nie ein neuer Restore lief, der das haette tun
   koennen.

   Fix: `-EnableException` an jeden verschachtelten dbatools-Aufruf ergaenzt, der bislang nur
   `-ErrorAction Stop` gesetzt hatte (`Restore-DbaDatabase`, `Export-DbaUser`,
   `Repair-DbaDbOrphanUser`, `Set-DbaDbOwner`, `Remove-DbaAgDatabase`, `Remove-DbaDatabase`,
   `Add-DbaAgDatabase`, `Set-DbaAgReplica`, `Get-DbaAgReplica`, alle betroffenen
   `Invoke-DbaQuery`-Aufrufe) - passend zum bereits etablierten Muster im Rest des Moduls (siehe
   z.B. `Get-sqmDatabaseAgMembership`, `Test-sqmBackupIntegrity`). `Connect-DbaInstance` bewusst
   ausgenommen (kennt laut fruehester Erfahrung in diesem Modul kein `-EnableException`, wirft aber
   ohnehin echte Exceptions bei Verbindungsfehlern). Zusaetzlich wird das Rueckgabeobjekt von
   `Restore-DbaDatabase` jetzt selbst geprueft (`if (-not $restoreResult) { throw ... }`) statt sich
   allein darauf zu verlassen, dass nichts geworfen wurde.

Zusaetzlich, unabhaengig von den drei Bugs oben: nach einem tatsaechlich erfolgreichen Restore
wird jetzt immer der TATSAECHLICHE Live-Zustand (`sys.databases.user_access_desc`) abgefragt und
bei Abweichung von MULTI_USER zurueckgesetzt - vorher hing dieser Ruecksprung an der eigenen
`$wasSingleUser`-Fahne, die nur gesetzt wird, wenn die Funktion SELBST vor dem Restore
SINGLE_USER erzwungen hatte. `RESTORE DATABASE` uebernimmt aber den User-Access-Modus, der zum
Zeitpunkt der Datensicherung im Backup selbst galt (Boot-Page der Datenbank) - stand die
Quelldatenbank beim Sichern in RESTRICTED_USER (ueblich bei einer Migrations-Sicherung wie unter
`F:\Transfer\`), kaeme eine wiederhergestellte Kopie in genau diesem Modus wieder hoch,
unabhaengig davon, ob `$wasSingleUser` je `$true` war - und ein sysadmin-Login (unter dem diese
Funktion laut NOTES laufen muss) koennte sich trotzdem weiter verbinden, sodass der Zustand
unbemerkt bliebe.

## [1.9.34.0] — 2026-07-31

### Fix: `Get-sqmADMemberGroups` fand auf einer echten Kunden-Domaene (LDAP-Fallback) weiterhin 0 Gruppen, obwohl der Account nachweislich Mitglied war

Nach dem Fix in 1.9.33.0 (LDAP-Fallback lief jetzt ueberhaupt an) blieb das Ergebnis auf
`BP.PROD.BANK.LBBW.SKO.DE` trotzdem bei 0 - ohne jede Fehlermeldung. Gegenprobe mit
`Get-sqmADGroupMembers` (die andere Richtung: "wer ist Mitglied dieser Gruppe") fand den
getesteten Account anstandslos per LDAP als Mitglied einer bekannten Gruppe. Zwei Bugs in
`Find-ParentGroups` (LDAP-Zweig) gefunden und behoben:

1. Der DN des gesuchten Members wurde roh in einen Gruppen-Suchfilter eingesetzt
   (`(member=$memberDN)`). Enthaelt der DN Zeichen, die im Filter anders escaped werden
   muessen als im DN selbst - z.B. Kommas bei `CN=Nachname, Vorname` (Standard-
   Namenskonvention in dieser Umgebung) - liefert die Suche lautlos 0 Treffer, keine
   Exception. Fix: `memberOf`-Attribut direkt vom gefundenen User-Objekt lesen (derselbe
   Rueckverweis-Mechanismus wie `Get-ADPrincipalGroupMembership`), kein DN-in-Filter mehr
   noetig.
2. Pro gefundener Gruppe wurde `InvokeGet("groupScope")` aufgerufen - kein echtes
   LDAP-Attribut (das AD-Schema kennt nur `groupType`; `groupScope` ist eine berechnete
   Eigenschaft des PowerShell-AD-Moduls). Ein ungueltiger Attributname wirft eine Exception,
   die den kompletten Gruppen-Datensatz (inklusive `SamAccountName`) aus der Ergebnisliste
   riss, bevor er hinzugefuegt wurde - selbst wenn die Suche selbst Treffer fand. Fix: jedes
   Attribut einzeln tolerant lesen (gleiches Muster wie bereits in
   `Get-sqmADGroupMembersRecursive` verwendet), `groupType` statt `groupScope`.

## [1.9.33.0] — 2026-07-31

### Fix: `Get-sqmADMemberGroups` und `Get-sqmADGroupMembersRecursive` lieferten auf Servern ohne ActiveDirectory-Modul stumm 0 Ergebnisse

Auf einer echten Kunden-Domaene (`BP.PROD.BANK.LBBW.SKO.DE`) meldeten beide Funktionen
"0 Groups"/"0 Members" ohne jede Fehlermeldung, auch nicht im Log. Ursache: der LDAP-Fallback
steckte im `catch`-Block des ActiveDirectory-Modul-Pfads:

```
try {
    if (Get-Module -ListAvailable -Name ActiveDirectory) { ... AD-Cmdlet-Pfad ... }
}
catch { ... LDAP-Fallback ... }
```

Ist das ActiveDirectory-Modul (RSAT) auf dem Zielserver schlicht nicht installiert, ist die
`if`-Bedingung einfach `$false` - das wirft **keine Exception**, der `catch`-Block (und damit
der komplette LDAP-Fallback) lief also nie an. Reproduziert im Log: nach der korrekt
aufgeloesten Domain kam sofort "0 Groups found", ohne einen einzigen Eintrag dazwischen.

Betraf `Get-sqmADMemberGroups` (`Find-ParentGroups`) und `Get-sqmADGroupMembersRecursive`
(`Expand-GroupMembers`) identisch. `Get-sqmADGroupMembers` war nicht betroffen - dort war der
Fallback bereits ueber ein explizites `$methodUsed`-Flag verdrahtet, nicht ueber `catch`.

Fix: beide Helper-Funktionen tragen jetzt dasselbe `$usedAdModule`-Flag-Muster. Der
LDAP-Fallback laeuft jetzt sowohl wenn das AD-Modul fehlt als auch wenn es eine Exception
wirft. Zusaetzlich werden beide Fehlerfaelle jetzt explizit als WARNING geloggt statt komplett
stumm zu bleiben.

## [1.9.32.0] — 2026-07-29

### Fix: `Get-sqmAgentJobScheduleReport` oeffnete den HTML-Bericht nicht automatisch

Alle anderen Report-Funktionen des Moduls unterstuetzen den Standard-Mechanismus zum
automatischen Oeffnen des erzeugten HTML-Berichts (`-NoOpen`-Switch plus Aufruf von
`Invoke-sqmOpenReport` nach dem Schreiben der Datei). `Get-sqmAgentJobScheduleReport` hatte
diesen Baustein noch nicht - der Bericht wurde erzeugt, aber nie geoeffnet. Jetzt konsistent
mit z.B. `Get-sqmDeadlockReport` und `Get-sqmWaitStatistics`.

## [1.9.31.0] — 2026-07-29

### Fix: erfolgreich gelaufene Jobs wurden im Schedule-Report als "Failed" gemeldet

`Get-sqmAgentJobScheduleReport` hatte drei nachweisbare Fehler in der Statusermittlung, alle gegen
eine echte SQL Server 2022-Instanz reproduziert:

1. **Ein Job, der noch nie gelaufen ist (oder dessen Historie vollstaendig purgiert wurde),
   wurde als "Failed" gemeldet statt als "noch nie gelaufen".** Die T-SQL-Anweisung
   `CASE WHEN jh.run_status = 1 THEN 'Success' ELSE 'Failed' END` faellt bei `run_status = NULL`
   (kein Historieneintrag vorhanden) in den ELSE-Zweig, weil `NULL = 1` in SQL weder wahr noch
   falsch, sondern UNKNOWN ist. Reproduziert: ein frisch angelegter, noch nie gestarteter Job
   lieferte `LastRunStatus = Failed`.

2. **`MAX()` auf die Ergebnis-Strings 'Success'/'Failed' aggregierte alphabetisch, nicht
   zeitlich** - 'Success' > 'Failed'. Ein Job, dessen tatsaechlich LETZTER Lauf fehlgeschlagen
   ist, aber irgendwann vorher einmal erfolgreich war, wurde als 'Success' gemeldet.
   Reproduziert: Lauf 1 erfolgreich, Lauf 2 (der spaetere) mit absichtlichem Fehler - die alte
   Abfrage lieferte weiterhin `Success`.

3. **Ein Job mit zwei oder mehr Zeitplaenen wurde durch den JOIN auf `sysjobschedules` und
   `sysschedules` vervielfacht** (2 Zeitplaene x N Historienzeilen), wodurch die GROUP BY-Abfrage
   mehrere Zeilen statt einer je Job lieferte. `$jobHistoryData | Where-Object JobName -eq ...`
   ergab dadurch ein Array statt eines einzelnen Datensatzes, und Felder wie `LastRunDate` und
   `LastRunStatus` wurden faelschlich als Arrays weiterverarbeitet. Reproduziert: `LastExecution`
   zeigte "Never" (die `[string]`-Konvertierung eines Arrays mit zwei Datumswerten ergibt einen
   durch Leerzeichen getrennten String, den `TryParse` als Ganzzahl ablehnt), `Schedule` zeigte
   "No Schedule" trotz zweier vorhandener Zeitplaene, `LastStatus` wurde zu `{Success, Success}`
   statt eines einzelnen Werts.

Die Abfrage trennt jetzt beide Fragen technisch voneinander: eine CTE mit
`ROW_NUMBER() OVER (PARTITION BY job_id ORDER BY instance_id DESC)` liefert genau eine Zeile je
Job - den tatsaechlich letzten Lauf. `instance_id` ist SQL Agents eigener, garantiert monoton
steigender Zaehler und damit zuverlaessiger als ein Vergleich von `run_date`/`run_time`. Die
Zeitplaene werden separat auf einen reprsentativen Zeitplan je Job reduziert (samt Gesamtzahl,
falls mehrere existieren, sichtbar als "(+1 weitere(r) Zeitplan/Zeitplaene)"), statt die Historie
zu vervielfachen. Ein Job ohne Historie bekommt jetzt den eigenen Status `Never Run` statt
`Failed` - er zaehlt in der Zusammenfassung weder als Erfolg noch als Fehlschlag.

**Getestet** gegen SQL Server 2022 auf DEV01 mit drei praeparierten Faellen (nie gelaufen, ein
Zeitplan mit Erfolg, zwei Zeitplaene, sowie ein Job mit Erfolg gefolgt von einem tatsaechlichen
Fehlschlag) - alle drei zeigen jetzt den korrekten Status. Dazu fuenf neue Pester-Tests
(`tests/Unit/Public/Get-sqmAgentJobScheduleReport.Tests.ps1`), die die Statusableitung ohne
Serverzugriff nachbilden; der entscheidende Test wurde per Mutation gegengeprueft (mit dem alten
Verhalten wieder eingebaut schlaegt er fehl). Volle Suite: 195 Tests, keine Fehlschlaege.

## [1.9.30.0] — 2026-07-29

### Neu: Datenbank-Modus (Kompatibilitaetsgrad) im Setup-Report

Die Datenbanktabelle in `Invoke-sqmSetupReport` hat eine Spalte "Datenbank-Modus" bekommen, und der
SERVER-Abschnitt weist den Standard der Instanz aus. Ausgegeben wird die SQL Server-Version, fuer
die der Grad steht, nicht nur die nackte Zahl: `2019 (150)` statt `150`. Die Zahl allein sagt nur
denen etwas, die die Tabelle auswendig koennen, dabei entscheidet genau dieser Wert darueber,
welches Verhalten und welcher Abfrageoptimierer fuer die Datenbank tatsaechlich gelten.

Abgedeckt sind 2000 bis 2025 (80 bis 170). Liegt eine Datenbank unter dem Stand ihrer Instanz, wird
das ausdruecklich vermerkt, denn genau diese Konstellation faellt sonst niemandem auf:

```
sqmCompatTest    Full    2019 (150), niedriger als die Instanz: 2022 (160)
```

Der Standard der Instanz wird aus dem Kompatibilitaetsgrad von `model` gelesen, also aus dem Wert,
den neu angelegte Datenbanken erhalten.

## [1.9.29.0] — 2026-07-28

### Fix: der Splunk-Status beschrieb den falschen Server

`Invoke-sqmSplunkConfiguration -Mode Test` wurde ohne Zielangabe aufgerufen und prueft damit den
Rechner, auf dem der Bericht ERZEUGT wird. Bei einem Bericht ueber eine entfernte Instanz stand im
Ergebnis also der Zustand einer voellig anderen Maschine, ohne dass das erkennbar war - im
Protokoll sichtbar als "=== DEV03 ===" waehrend ueber DEV01 berichtet wurde.

Laeuft die berichtete Instanz auf dem lokalen Rechner, wird weiterhin lokal geprueft. Sonst wird der
Zielrechner ueber `-ComputerList` adressiert. Zusaetzlich wird das Ergebnis jetzt streng bewertet:
schlaegt die Remoteverbindung fehl, liefert die Funktion trotzdem ein Objekt mit
`IsConfigured = $false` zurueck. Das allein auszuwerten hiesse, "nicht erreichbar" als "nicht
konfiguriert" zu melden. Gemeldet wird deshalb nur dann ein Zustand, wenn die Antwort auch
nachweislich vom gefragten Rechner kommt und einen auswertbaren Status hat, sonst
"Nicht ermittelbar" mit Grund.

### Neu: Abschnitt CLUSTER & HOCHVERFUEGBARKEIT

Vollstaendig ueber die SQL-Verbindung, ohne WinRM, und damit garantiert von der berichteten
Instanz:

- Failover Cluster (FCI) ja/nein, bei ja mit virtuellem Namen, aktivem Knoten und allen Knoten aus
  `sys.dm_os_cluster_nodes` samt Status
- AlwaysOn aktiviert ja/nein
- WSFC-Name, Quorumtyp und -zustand aus `sys.dm_hadr_cluster`, dazu alle Clustermitglieder aus
  `sys.dm_hadr_cluster_members` mit Typ, Zustand und Stimmenzahl - auch die Knoten, auf denen diese
  Instanz gar nicht laeuft
- jede Availability Group mit allen Replikaten: Rolle, Verfuegbarkeitsmodus, Failovermodus und
  Synchronisierungszustand
- alle Listener mit DNS-Name und Port

Damit beantwortet der Bericht auch die Frage nach weiteren Knoten, ohne dass man sich dafuer auf
einen der beteiligten Server verbinden muss.

**Getestet** gegen SQL 2022 auf DEV01: Einzelinstanz ohne AlwaysOn wird korrekt als solche
ausgewiesen, der Splunk-Abschnitt meldet nicht mehr faelschlich den lokalen Rechner. Der Cluster-
und AG-Zweig selbst konnte mangels verfuegbarem Cluster nicht durchgespielt werden.

## [1.9.28.0] — 2026-07-28

### Fix: Sicherungen wurden als fehlend gemeldet, obwohl gesichert wurde

Die Kachel "Backup Jobs" in `Invoke-sqmSetupReport` bewertete ausschliesslich SQL Agent-Jobs, deren
Name `backup` oder `bkp` enthaelt. Wird ueber ein externes Werkzeug gesichert - TDP/TSM, ein
zentraler Backupserver, ein Scheduler ausserhalb des SQL Servers - gibt es solche Jobs nicht, und
der Bericht meldete `NO BACKUP JOBS`, obwohl jede Nacht sauber gesichert wurde.

Die Bewertung kommt jetzt aus `msdb.dbo.backupset`, also aus der tatsaechlichen Sicherungshistorie.
Dort steht jede Sicherung, unabhaengig davon, wer sie ausgeloest hat, auch die ueber Virtual Device
Interface laufenden Sicherungen von TDP/TSM. Gemeldet wird, wie viele Datenbanken ueberhaupt keine
Vollsicherung haben (rot, mit Namen) beziehungsweise aelter als sieben Tage sind (orange), sonst
gruen mit dem Alter der aeltesten Sicherung. Die Agent-Jobs stehen weiterhin als Zusatzinformation
dabei, nur nicht mehr als Bewertungsgrundlage.

Der Fehler ging in beide Richtungen: bei der Pruefung gegen eine Testinstanz meldete die alte Logik
"OK (5 jobs)", waehrend 11 von 20 Datenbanken tatsaechlich nie gesichert worden waren.

### Fix: falsches Dienstkonto fuer den SQL-Dienst

Die Dienstkonten wurden ueber `Get-Service` und `Get-CimInstance Win32_Service` **ohne**
`-ComputerName` gelesen. Beides fragt damit den Rechner ab, auf dem das Skript laeuft: bei einem
Bericht ueber eine entfernte Instanz wurde also das Konto des lokalen Rechners ausgewiesen. Auf
einem Host mit mehreren Instanzen kam durch `Select-Object -First 1` zusaetzlich eine beliebige
davon heraus.

Gelesen wird jetzt `sys.dm_server_services`. Die DMV liefert genau die Dienste der verbundenen
Instanz, ohne WinRM, samt Status und Starttyp.

### Neu im Bericht

Abschnitt **SERVER**: Collation, Edition und Produktversion, Anzahl logischer Prozessoren nebst
Sockelzahl und Scheduler, sowie der OS-Arbeitsspeicher. Alles aus `SERVERPROPERTY` und
`sys.dm_os_sys_info`, also ueber die SQL-Verbindung und damit unabhaengig von WinRM.

Abschnitt **INSTALLIERTE KOMPONENTEN**: Volltextsuche (SQL-seitig sicher feststellbar), Integration
Services, Analysis Services und Reporting Services sowie der Monitoring-Registry-Schluessel aus
`Invoke-sqmMonitoringKey`. Die letzten vier sind Hostangaben und brauchen WinRM. Ist das nicht
moeglich, steht dort ausdruecklich **"nicht ermittelbar"** samt Grund, nicht "nicht installiert" -
fuer SSIS und SSRS wird ersatzweise geprueft, ob ein SSISDB- beziehungsweise ReportServer-Katalog
auf dieser Instanz liegt, was ebenfalls als Indiz und nicht als Nachweis benannt wird.

**Getestet** gegen SQL 2022 auf DEV01 (Windows, ohne WinRM-Zugriff, also der Fallback-Pfad) und
gegen SQL 2022 unter Linux im Container. Dienstkonten kommen nachweislich von der Zielinstanz
(`NT Service\MSSQLSERVER`), nicht mehr vom ausfuehrenden Rechner.

## [1.9.27.1] — 2026-07-28

### Fix: -Confirm:$false an Export-DbaUser hat jeden Restore verhindert

`Invoke-sqmRestoreDatabase` ist beim User-Export gescheitert und hat den Lauf danach beendet, ohne
dass ein Restore stattgefunden hat:

```
UserExport  Failed  Fehler beim Export der User: Es wurde kein Parameter gefunden,
                    der dem Parameternamen "Confirm" entspricht.
```

Ursache war 1.9.26.0 ("pass -Confirm:$false to every nested dbatools cmdlet explicitly"): der
Parameter wurde pauschal an jeden genesteten dbatools-Aufruf gehaengt. `Export-DbaUser` unterstuetzt
ShouldProcess aber nicht (geprueft gegen dbatools 2.8.2), und der Aufruf schlaegt damit sofort mit
einer ParameterBindingException fehl. Da der `catch` des User-Exports den Lauf per `return`
beendet, war der Restore als Ganzes blockiert - die Meldung liess das nur nicht erkennen.

`-Confirm:$false` entfaellt an dieser Stelle. Unterdrueckte Rueckfragen laufen jetzt zusaetzlich
zentral ueber `$ConfirmPreference = 'None'` im begin-Block, das wirkt auf jedes Cmdlet unabhaengig
davon, ob es den Parameter ueberhaupt kennt, und ist gegen kuenftige dbatools-Versionen robust. Die
uebrigen acht Aufrufstellen wurden geprueft, dort ist `-Confirm` jeweils vorhanden
(`Remove-DbaAgDatabase`, `Remove-DbaDatabase`, `Repair-DbaDbOrphanUser`, `Set-DbaDbOwner`,
`Set-DbaAgReplica`, `Add-DbaAgDatabase`, `Set-sqmSqlPolicyState`).

Ein neuer Test scannt die Datei per AST und meldet jeden Befehl, der `-Confirm` erhaelt, obwohl das
aufgeloeste Cmdlet den Parameter nicht kennt. Per Mutation gegengeprueft: mit dem alten Aufruf
wieder eingebaut schlaegt er fehl.

**Getestet gegen eine echte Instanz (DEV01, SQL 2022, ohne AlwaysOn), unter Windows PowerShell
5.1:** Backup mit definiertem Inhalt gezogen, Datenbank danach veraendert, `Invoke-sqmRestoreDatabase`
ausgefuehrt, Inhalt exakt auf den Backup-Stand zurueck, acht Schritte ohne Fehlschlag
(UserExport, RestoreStep, UserImport, FixOrphans, RemoveOrphanWindowsLogins, SetDbOwner),
Datenbank danach ONLINE und MULTI_USER.

## [1.9.27.0] — 2026-07-28

### Fix: AG-Erkennung konnte "nicht ermittelbar" nicht von "keine AG" unterscheiden

`Invoke-sqmRestoreDatabase` ist bei einer Datenbank, die nachweislich Mitglied einer Availability
Group war, in den Standalone-Pfad gelaufen. Es hat das Entfernen aus der AG uebersprungen und ist
erst mehrere Schritte spaeter an den Operationen gescheitert, die SQL Server bei einer AG-Datenbank
grundsaetzlich ablehnt:

```
[Invoke-DbaQuery] The operation cannot be performed on database "OrderDB" because it is involved in
a database mirroring session or an availability group. ALTER DATABASE statement failed.
[Restore-DbaDatabase] RESTORE cannot operate on database 'OrderDB' because it is configured for
database mirroring or has joined an availability group.
```

Ursache war die Erkennung selbst:

```powershell
$agDbCheck = Get-DbaAgDatabase -SqlInstance $SqlInstance -Database $finalDbName -ErrorAction SilentlyContinue
if ($agDbCheck) { ... }
```

Fehlende Rechte (`VIEW ANY DEFINITION`), eine stolpernde SMO-Enumeration oder eine Verbindung zu
einer anderen Instanz als gemeint liefern alle dasselbe leere Ergebnis wie eine echte
Standalone-Datenbank. Der unterdrueckte Fehler machte aus "konnte ich nicht feststellen"
stillschweigend ein "ist in keiner AG" - und ausgerechnet daran haengt der Schritt, der den Restore
ueberhaupt erst moeglich macht.

Neu ist die private Hilfsfunktion `Get-sqmDatabaseAgMembership`. Sie fragt direkt die
Katalogsichten (`sys.availability_databases_cluster` fuer die Mitgliedschaft, clusterweit von jedem
Replikat lesbar, und `sys.dm_hadr_availability_replica_states` fuer die aktuelle Primary) und
beantwortet drei Zustaende statt zwei: AlwaysOn nicht aktiviert, aktiviert aber kein Mitglied, und
nicht ermittelbar. Der dritte Fall wirft jetzt, statt den Lauf auf einer falschen Annahme
fortzusetzen. Steht die Mitgliedschaft per Katalogsicht fest, laesst sich das SMO-AG-Objekt aber
nicht laden, bricht die Funktion ebenfalls ab, statt die Datenbank am Ende standalone
zurueckzulassen.

### Primary-Rueckfall zeigte auf die verbundene Instanz statt auf die Primary

War `AvailabilityGroup.PrimaryReplicaServerName` leer (etwa waehrend eines Failovers), fiel die
Funktion auf die verbundene Instanz zurueck. Ist das ein Sekundaerreplikat, scheitern Restore und
`ALTER DATABASE` dort aus demselben Grund erneut. Jetzt wird zuerst die per DMV ermittelte Primary
verwendet und erst danach, mit deutlicher Warnung, die verbundene Instanz.

### Weniger Rauschen im Log auf Einzelinstanzen

Die Pruefung "hat die Instanz genau eine AG, der die Datenbank beitreten soll" rief
`Get-DbaAvailabilityGroup` auch dann auf, wenn AlwaysOn auf der Instanz gar nicht aktiviert ist.
Das erzeugte bei jedem Restore auf einer Einzelinstanz die Warnung "Availability Group (HADR) is
not configured for the instance", die im Betrieb wie ein Problem aussieht, aber der Normalzustand
ist. Der Aufruf entfaellt jetzt in diesem Fall.

**Getestet:** Erkennung auf einer Instanz ohne AlwaysOn (sauberes "nein", kein Abbruch), Fehlerfall
auf einer nicht erreichbaren Instanz (Ausnahme statt stillem "nein"), beide Katalogabfragen gegen
SQL 2022, sowie der vollstaendige Standalone-Pfad von `Invoke-sqmRestoreDatabase` bis zum
Restore-Schritt. Der AG-Pfad selbst liess sich mangels verfuegbarer Availability Group nicht
durchspielen.

Dazu acht neue Pester-Tests in `tests/Unit/Public/Invoke-sqmRestoreDatabase.Tests.ps1`, die alle
sechs Zustaende der Erkennung abdecken und festhalten, dass der Lauf abbricht, BEVOR User-Export
oder Restore anlaufen, wenn die AG-Zugehoerigkeit nicht ermittelbar ist. Der entscheidende Test
wurde per Mutation gegengeprueft: mit dem alten stillen Fallback wieder eingebaut schlaegt er fehl.
Die vollstaendige Suite laeuft mit 189 Tests ohne Fehlschlag durch.

## [1.9.26.2] — 2026-07-28

### Fix: doppelte Parameterbindung brach 11 Aufrufe unter Windows PowerShell 5.1 ab

Elf Aufrufstellen in fuenf Funktionen splatteten eine Hashtable, die bereits
`ErrorAction = 'Stop'` trug, und setzten am selben Aufruf zusaetzlich ein explizites
`-ErrorAction`. Windows PowerShell 5.1 lehnt das mit `ParameterBindingException`
(`ParameterAlreadyBound`) ab, PowerShell 7 toleriert es stillschweigend — der Fehler ueberlebt
also jeden Test unter PS 7 und schlaegt erst auf der Zielplattform zu, die das Manifest mit
`PowerShellVersion = '5.1'` deklariert. Derselbe Fehler hatte in `sqmDataTransfer` 0.1.17.1
jeden regulaeren Resume-Lauf abgebrochen.

Betroffen waren `Set-sqmSsrsConfiguration` (4), `Set-sqmSsrsHttpsCertificate` (4),
`Install-sqmSsrsReportServer` (1), `Copy-sqmLogins` (1) und `Get-sqmLongRunningQueries` (1).
Bei den drei SSRS-Funktionen existierte die Splat-Hashtable praktisch nur, um `ErrorAction` zu
transportieren; dort ist der Schluessel entfallen, das explizite `-ErrorAction` je Aufruf bleibt.
Bei `Copy-sqmLogins` und `Get-sqmLongRunningQueries` wird umgekehrt der redundante explizite
Parameter weggelassen, weil dort weitere Aufrufstellen auf dem Hashtable-Wert aufsetzen.

Am gravierendsten war `Copy-sqmLogins`: die Ermittlung des `sa`-Kontos ueber die well-known SID
`0x01` — die dafuer sorgt, dass auch ein **umbenanntes** `sa` vom Login-Abgleich ausgeschlossen
wird — stand in einem `try` mit leerem `catch { }`. Unter PowerShell 5.1 scheiterte die Bindung,
der leere catch verschluckte den Fehler, und ein umbenanntes `sa` wurde ohne jede Meldung in den
Abgleich aufgenommen.

### Fix: `isset` in Install-sqmSsrsReportServer war kein PowerShell

Die Aufraeumzeile der SSRS-Vorhandenseinspruefung lautete `if (isset $checkSession)`. `isset`
ist PHP und im Modul nirgends definiert, der Aufruf warf also zwingend. Da er im selben `try`
stand wie die Pruefung selbst, landete jeder Lauf im `catch` und das Ergebnis war immer
"SSRS ist nicht installiert" — unter PowerShell 7 wegen `isset`, unter 5.1 schon eine Zeile
frueher wegen der doppelten Bindung. Korrigiert zu `if ($checkSession)`.

### Stille catch-Bloecke an zwei sicherheitsrelevanten Stellen protokollieren jetzt

Beide oben genannten Fehler konnten nur deshalb unbemerkt bleiben, weil ein leerer bzw.
pauschaler `catch` sie in ein harmlos aussehendes Ergebnis verwandelt hat. Die `sa`-Erkennung in
`Copy-sqmLogins` und die Vorhandenseinspruefung in `Install-sqmSsrsReportServer` setzen im
Fehlerfall jetzt eine WARNING ab, die benennt, welche Annahme stattdessen gilt. Das Verhalten
selbst bleibt unveraendert.

### Neu: Tools/Test-DuplicateParameterBinding.ps1

AST-basierte Pruefung, die genau dieses Muster modulweit findet — inklusive nachtraeglicher
Index-Zuweisungen (`$p['ErrorAction'] = 'Stop'`), aller Common Parameter und der
Parameter-Abkuerzungen (`-ea`, `-wa`). Haengt im Pre-Push-Hook und als eigener Schritt in der CI.
Ein reiner Import-Test findet diese Fehlerklasse nicht, da sie erst zur Aufrufzeit auftritt.

## [1.9.26.1] — 2026-07-17

### Fix: DiskFreeSpaceThresholdPct fehlte ausserhalb der kundenspezifischen Umgebung

`DiskFreeSpaceThresholdPct` wurde ausschliesslich in einem kundenspezifischen Konfigurationsblock
gesetzt und fehlte in den neutralen Standardwerten — obwohl `Set-sqmConfig` den Schluessel als
Parameter anbietet. Fuer alle Nutzer ausserhalb dieser Umgebung (also jeden, der ueber die
PSGallery installiert) existierte er damit gar nicht im Config-Store:
`Get-sqmConfig -Key 'DiskFreeSpaceThresholdPct'` lief in den Nicht-gefunden-Zweig, warnte und
lieferte `$null`, was `[int]$null` zu **0** machte.

- **`Get-sqmDiskInfoByDriveLetter`** war betroffen: mit Schwellwert 0 ist `$freePercent -lt 0`
  nie wahr, `$extendNeededGB` blieb also fuer jedes Laufwerk auf 0. Die Berechnung "wie viele GB
  muss erweitert werden" war ausserhalb dieser kundenspezifischen Umgebung still wirkungslos.
- **`Get-sqmServerHardwareReport`** fing den Wert bereits per `if ($diskThreshold -le 0) { 10 }`
  ab (zwei Stellen) und war inhaltlich korrekt — setzte aber die ueberfluessige Warnung ab.
- Die Warnung listete zudem bei jedem Aufruf saemtliche Konfigurationsschluessel ins Log.

Der Schluessel steht jetzt mit Default `10` in den neutralen Standardwerten, analog zu den
uebrigen `Check*`-Grenzwerten. Der Config-Store hat damit ausserhalb dieser Umgebung 32 statt 31
Schluessel.

## [1.9.26.0] — 2026-07-16

### Fix: Get-sqmWaitStatistics wies Leerlauf als Wartezeit aus

**BEHAVIOUR CHANGE:** Die Idle-Liste stammte aus einer Zeit vor SQL 2016 und kannte weder
`SOS_WORK_DISPATCHER` (2019+) noch `QDS_*` (2016+), `PREEMPTIVE_XE_DISPATCHER` oder
`MEMORY_ALLOCATION_EXT`. Trotz `IncludeIdle=False` landeten die im Report — und weil sie
dauerhaft im Leerlauf mitlaufen, dominieren sie jede Summe. Auf einer echten 2022er
Kundeninstanz (Top 25, 66.845.984 Sek. gesamt):

- `SOS_WORK_DISPATCHER` allein **88,3 %** der ausgewiesenen Wartezeit, dazu `QDS_*` mit 3,4 %.
- Damit war `WaitTimePct` wertlos: der eigentliche Befund — `CXCONSUMER`/`CXPACKET`/`CXSYNC_PORT` —
  erschien als harmlose 6,6 %.

Die Liste folgt jetzt der etablierten SQLskills-Ignore-Liste (Paul Randal), inklusive der Typen aus
2016/2017/2019 (`QDS_*`, `SOS_WORK_DISPATCHER`, `PARALLEL_REDO_*`, `PVS_PREALLOCATE`,
`PREEMPTIVE_XE_*`). Auf demselben Datensatz bleiben statt 66.845.984 noch **4.945.737 Sek.** echte
Wartezeit uebrig, und Parallelismus steht mit **88,6 %** da, wo er hingehoert.

Die Idle-Typen behalten ihre Kategorie und Empfehlung — mit `-IncludeIdle` sind sie weiterhin
sinnvoll beschriftet, nur eben nicht mehr im Default-Report.

`CXSYNC_PORT` wird als `Parallelism` gefuehrt statt als `Other`; mit 17,8 % der bereinigten
Wartezeit gehoert es zum Befund und nicht in die Restkategorie.

### Fix: Get-sqmWaitStatistics feuerte Empfehlungen auf die blosse Summe

**BEHAVIOUR CHANGE:** Die Recommendation-Spalte bewertete kumulierte Summen. Die wachsen aber allein
mit der Uptime, nicht mit dem Problem. Auf derselben Instanz:

- `PAGEIOLATCH_SH` mit **2,05 ms** Durchschnitt -> "Disk I/O bottleneck". 2 ms ist gesundes Storage.
- `SOS_SCHEDULER_YIELD` mit **0,12 ms** Durchschnitt -> "CPU pressure". Der instanzweite
  Signal-Wait-Anteil lag bei **2,7 %**, also weit weg von CPU-Druck.

Empfehlungen haengen jetzt an Schwellwerten, je nach dem, was den Wait-Typ tatsaechlich verraet:

- **`MinAvgWaitMs`** — Durchschnittsdauer, fuer I/O, Locks, Latches, Netzwerk.
  `PAGEIOLATCH_*` ab 10 ms, `WRITELOG` ab 5 ms, `LCK_M_*` ab 500 ms.
- **`MinWaitPct`** — Anteil an der bereinigten Wartezeit, fuer Parallelismus und Memory. Dort sind
  viele kurze Waits normal; weh tun sie erst in der Masse. Eine Durchschnittsschwelle haette hier
  genau den echten Befund verschluckt (`CXPACKET` liegt bei 2,31 ms).
- **`MinSignalWaitPct`** — instanzweiter Signal-Wait-Anteil, fuer `SOS_SCHEDULER_YIELD`. Das ist das
  etablierte Mass fuer CPU-Druck; die absolute Summe sieht auf jeder Instanz mit genug Uptime gross aus.
- Ohne Schwellwert wird immer gemeldet — `THREADPOOL` ist nie harmlos.

Unterschreitet ein Wait seinen Schwellwert, bleibt die Zelle **nicht leer**, sondern nennt den
gemessenen Wert und die Schwelle ("Unauffaellig: Durchschnitt 2,05 ms liegt unter dem Schwellwert
von 10 ms"). Sonst raet der Leser, ob "unauffaellig" oder "nicht bewertet" gemeint ist.

Neue Spalte **`SignalWaitPct`** je Wait, damit der Report die CPU-Bewertung selbst belegt. Der
instanzweite Anteil steht im Log.

## [1.9.25.0] — 2026-07-16

### Feature: Get-sqmLoginPermissions — Logins mit ihren Datenbankberechtigungen

Login-zentrierter Berechtigungsreport: Serverrollen und explizite Serverrechte, dazu je Datenbank
der zugeordnete User mit seinen Datenbankrollen und GRANT/DENY-Rechten. Eine flache Zeile je
Berechtigung, damit sich das Ergebnis filtern und nach CSV/HTML exportieren laesst.

- Die Zuordnung Login -> DB-User laeuft ueber die **SID, nicht ueber den Namen**. Beide duerfen
  abweichen, und sie tun es in der Praxis: auf der Testinstanz haengt am Login `sqmTestLogin` der
  User `sqmTestUser`. Ein Namensabgleich haette diese Berechtigung schlicht nicht gefunden.
- DB-User ohne passenden Login werden mit `-IncludeOrphanedUsers` als verwaist ausgewiesen
  (`IsOrphaned`), inklusive ihrer Rechte — sonst verschwindet genau der Fall, der sicherheitlich
  interessant ist.
- Alle UNION-Spalten tragen explizites `COLLATE DATABASE_DEFAULT`. Ohne das bricht die Abfrage mit
  einem Sortierungskonflikt ab, weil `sys.database_principals.name` (sysname,
  `Latin1_General_CI_AS_KS_WS`) und `permission_name` (`Latin1_General_CI_AS`) unterschiedlich
  sortieren. Auf der Testinstanz war das reproduzierbar.
- Nicht erreichbare oder offline Datenbanken werden mit Warnung uebersprungen statt den Lauf zu
  killen.

### Feature: Get-sqmLoginLastAccess — letzter Zugriff je Login, mit Quelle und Konfidenz

SQL Server speichert einen "letzten Login" **nirgends** persistent. Die Funktion sammelt deshalb nur,
was die Instanz wirklich belegen kann, und liefert zu jedem Wert `Source` und `Confidence` mit:

- `Live` — `sys.dm_exec_sessions`, also nur bestehende Sessions. Jeder Dienstneustart setzt das
  zurueck, weiter als `sqlserver_start_time` kann die Quelle nie zurueckblicken. Der Wert wird als
  `CoverageSince` mitgegeben, damit ein leeres Ergebnis einordenbar bleibt.
- `ErrorLog` — erfolgreiche Anmeldungen im Fehlerprotokoll. Nur verfuegbar bei `AuditLevel` 1 oder 3;
  der **Default 2 protokolliert ausschliesslich Fehlversuche** und liefert hier nichts. Wird erkannt
  und gemeldet, statt stillschweigend leer zu bleiben.
- Ohne Nachweis: `LastAccess = $null`, `Confidence = 'Unknown'` plus `Note`. Das heisst
  "nicht belegbar", **nicht** "nie benutzt" — die Unterscheidung wird bewusst nicht eingeebnet.

Der ErrorLog-Parser ist sprachneutral: die Vorlagen fuer 18453/18454 kommen aus `sys.messages` der
Instanz und werden zur Regex gebaut (`ConvertTo-sqmMessageRegex`, privat). Noetig, weil die Meldungen
lokalisiert sind — Englisch quotet einfach (`user 'x'`), Deutsch doppelt (`Benutzer "x"`), und die
Platzhalter unterscheiden sich (`%.*ls` vs `%1!`). Eine fest verdrahtete Regex haette auf jeder
deutschen Instanz still nichts gefunden. Gegen die echten Vorlagen in Englisch, Deutsch und
Franzoesisch geprueft, inkl. Namen mit Backslash und Apostroph; die Fehlermeldung 18456 matcht die
Erfolgs-Regex nachweislich nicht.

`DaysSince` rechnet gegen `GETDATE()` der Instanz, nicht gegen die Uhr des Clients — bei Zeitversatz
kamen sonst negative Werte heraus (auf der Testinstanz reproduziert).

Windows-**Gruppen**logins bekommen einen Hinweis: Mitglieder verbinden sich mit ihrem eigenen
AD-Konto, die Session wird nie der Gruppe zugeordnet. Ein leerer Wert ist dort erwartbar.

### Fix: Invoke-sqmLoginAudit meldete aktive Logins als "nie verwendet"

**BEHAVIOUR CHANGE:** Die Abfrage lieferte `NULL AS LastLogin` — eine feste Konstante, keine Spalte.
Damit war die Inaktivitaetspruefung tot und jeder Login fiel in den `elseif`-Zweig. Folge:

- **Falsch positiv:** jeder aktivierte SQL-Login, der aelter als die Schwelle war, wurde als
  "seit X Tagen nie verwendet" gemeldet — auch wenn er in derselben Sekunde verbunden war. Ein
  gestern benutzter und ein nie benutzter Login waren nicht unterscheidbar.
- **Falsch negativ:** Windows-Logins bekamen nie einen Inaktivitaetsbefund, weil der Zweig auf
  `SQL_LOGIN` filterte. Ein seit Jahren toter Domaenen-Account blieb unauffaellig.

Neu: der letzte Zugriff kommt aus `Get-sqmLoginLastAccess`. `Inactive` wird nur noch gemeldet, wenn
der Zugriff **belegt** und aelter als die Schwelle ist — mit Datum und Quelle im Befund. Der
Befundtyp `NeverUsed` entfaellt ersatzlos; er war nicht belegbar.

Reicht die Datenlage grundsaetzlich nicht, meldet der Report das **einmal pro Instanz**
(`NoAccessTracking`) statt pro Login. Ein Report, der auf einer Standardinstanz jeden Login
anmeckert, uebertoent jeden echten Befund — die Luecke gehoert zur Instanz, nicht zum Login.
Neuer Schalter `-SkipAccessCheck` fuer Konten ohne `VIEW SERVER STATE` / `xp_readerrorlog`.
### Fix: letzter `HHmsqm`-Rest in `Private\`

`Test-sqmLoggingPath` trug die Formatzeichenfolge `yyyyMMddHHmsqmfff` noch. Der Sweep in 1.9.24.1
hatte nur `Public\` geprueft, deshalb blieb sie stehen. Auswirkung gering — der Name enthaelt
zusaetzlich `Get-Random`, und die Datei wird sofort wieder geloescht —, aber es ist derselbe Defekt.

## [1.9.24.1] — 2026-07-16

### Fix: corrupted timestamp format string in 19 functions, and lost report paths in Invoke-sqmQueryStore

- The .NET format string `yyyyMMdd_HHmsqm` appeared in 21 places across 19 functions in `Public\` —
  the residue of a search/replace for the `sqm` module prefix that ate the `mss` of `HHmmss`. It is
  a legal format string, so nothing ever threw: `m` is minutes without zero-padding, `s` is seconds
  without zero-padding, `q` is not a format specifier and is emitted literally. `18:12:05` became
  `1812q1` instead of `181205` — seconds effectively lost, minutes unpadded, a stray `q` in the
  filename. All 21 now read `yyyyMMdd_HHmmss`, matching the sibling functions that were never
  corrupted.
- **This was not only cosmetic.** `Invoke-sqmRestoreDatabase` (pre-restore safety backup) and
  `Invoke-sqmUserDatabaseBackup` used the broken stamp for `.bak` FILENAMES. Because the format
  collapses `HHmmss` to a value that no longer distinguishes seconds, two backups of the same
  database inside the same minute produced an identical filename and the second silently overwrote
  the first — including the safety backup taken immediately before a restore.
- `Invoke-sqmQueryStore` additionally wrote both of its reports to the wrong place. Lines 603/641
  interpolated `"$baseFile_TopQueries.csv"` and `"$baseFile_Issues.txt"`; an underscore is a legal
  character in a PowerShell variable name, so these parsed as the single, undefined variables
  `$baseFile_TopQueries` / `$baseFile_Issues`, expanded to empty, and the paths became literally
  `.csv` and `.txt` in the process's current directory. `$OutputPath` was ignored (the directory was
  created and left empty) and every database in the loop overwrote the previous one's file. Now
  `"${baseFile}_..."`, the brace form already used on the adjacent line 598.
- Both defects share a failure mode: legal syntax, no exception, wrong output. The QueryStore log
  line had been printing `gespeichert: .csv` all along.
- Verified: no occurrence of `HHmsqm` remains under `Public\`; no bare `$var_suffix` interpolation
  remains; all files in `Public\` parse without errors and retain their UTF-8 BOM.

## [1.9.24.0] — 2026-07-15

### Feature: Invoke-sqmRestoreTest — evidence is now localized (en-US / de-DE)

**BEHAVIOUR CHANGE:** the evidence report used to be German unconditionally. It now follows the
module configuration key `Language`, whose default is `en-US` — so after this update the report is
**English by default**. German output: `Set-sqmConfig -Language de-DE` (once per machine; the value
is persisted). Everything else is unaffected — only this function's TXT/HTML evidence is localized.

- First function in the module to actually use the localization infrastructure. `Get-sqmString`,
  `_s`, `Private\Strings\de-DE.psd1` and `en-US.psd1` have shipped for a while but were used by
  0 of 153 functions; the `Language` default of `en-US` was therefore never exercised. Restore-test
  evidence is the natural first candidate: it is the output most likely to be handed to an
  international auditor.
- 36 new string keys per language file (`RestoreTest_*`). Verified that both files carry all keys
  and that every key used in code exists in both.
- Number formatting follows the report language, not the OS. Format-sqmFileSize/-TimeSpan format via
  `"{0:N2}"` against the CURRENT culture, so on a German Windows an English report would have read
  "213,08 MB" — which an English reader parses as 213 THOUSAND. The thread culture is now set to
  the report language around the formatting and restored in a `finally`, so a failure cannot leave
  the session's culture altered. Verified: en-US gives "213.08 MB", de-DE gives "213,08 MB", and
  the session culture is unchanged afterwards.
- The TXT label column width is now computed rather than hardcoded. Translated labels differ in
  length ("Datenmenge (Backup)" vs "Data volume (backup)"), and the previously fixed padding would
  have broken the alignment in whichever language it was not written for.

## [1.9.23.1] — 2026-07-15

### Fix: Invoke-sqmRestoreTest reported "0 B" for data volume and throughput in a real environment

- Reported from a production environment: the evidence showed 0 B for data volume and throughput
  even though the restore itself succeeded. Not reproducible on the lab instance, where
  Restore-DbaDatabase returns BackupSize as a dbatools Size object.
- Root cause: the size was read as `[long]$row.BackupSize.Byte`, guarded only by
  `if ($row.BackupSize)`. That guard passes for ANY non-null value, but `.Byte` only exists on the
  dbatools Size object. Where dbatools hands back a plain numeric value (or $null) instead -
  version- and code-path-dependent - `.Byte` resolves to $null, `[long]$null` is 0, and the
  measurement silently became 0 B. A restore test that documents "0 B" is worthless as evidence,
  and it failed silently: Status still said Success.
- `ConvertTo-sqmSizeBytes` now handles all shapes: Size object (.Byte), plain numeric value,
  numeric string, $null, and anything unusable. Verified against each.
- Added a fallback: if the restore result yields no usable size, it is read from the backup header
  (RESTORE HEADERONLY), where BackupSize/CompressedBackupSize are plain Int64 and independent of
  how dbatools types them. Deduplicated by BackupSetGUID, because every stripe of a striped backup
  reports the same set with the same total size - summing naively would multiply the data volume.
  The chain case (Full/Diff/Log) has distinct GUIDs and still sums correctly.
- If the size cannot be determined at all, the evidence now says "nicht ermittelbar" instead of
  "0 B", the physical-size note says "unbekannt" instead of claiming (un)compressed, and an ERROR
  is logged. An unknown number must not masquerade as a measured zero.
- The result object carries `SizeSource` (`RestoreResult`, `BackupHeader`, `Unknown`) so the origin
  of the number is visible.

## [1.9.23.0] — 2026-07-15

### Feature: Invoke-sqmRestoreTest — auditable restore test (success, data volume, throughput, duration)

- New function for the recurring "prove your restores work" obligation: restores a backup into a
  copy under a different name, measures the restore and writes the evidence as TXT + HTML into
  `<OutputPath>\RestoreTest` (default `C:\System\WinSrvLog\MSSQL\RestoreTest`), using the module's
  standard report helpers (ConvertTo-sqmHtmlReport, Get-sqmReportReference, Invoke-sqmOpenReport).
- Deliberately a separate function rather than an extension of Invoke-sqmRestoreDatabase, and with
  NO AlwaysOn handling: a restore test produces a throwaway copy, which must never be joined to an
  availability group. Invoke-sqmRestoreDatabase remains the AG-aware productive restore.
- Safety model - a restore test must never destroy existing data:
  - The target name must start with `RestoreTest_` (rejected before a connection is even opened),
    and must differ from the source database name.
  - An existing target aborts the run unless `-AllowReplaceExistingTestDatabase` is given; only
    then is WITH REPLACE used, and only for a `RestoreTest_`-prefixed name.
  - If the target does not exist, the restore runs WITHOUT REPLACE, so SQL Server itself refuses
    to overwrite anything should the name unexpectedly be taken.
  - `-ReplaceDbNameInFile` renames the physical files, so the restore can never write over the
    source database's data files.
  - The `RestoreTest_` prefix is a code constant, not a config key - a settable guard is no guard.
  - The optional `-RemoveTestDatabase` drop re-checks the prefix independently.
- The test database is KEPT by default (customers frequently want to test against the copy);
  `-RemoveTestDatabase` cleans up.
- Duration and throughput are measured as wall-clock time around the restore, NOT taken from
  dbatools' `DatabaseRestoreTime`: that value only has whole-second resolution. Verified on DEV01 -
  SQL reported 00:00:01 for a restore that actually took 2.42s, which would have inflated the
  documented throughput from a true 94 MB/s to 228 MB/s. The SQL-reported value is still carried in
  the result object as `SqlReportedRestoreTime` for reference.
- Data volume is reported as BackupSize (logical), formatted via Format-sqmFileSize (auto-scales to
  MB/GB/TB). For compressed backups CompressedBackupSize (physically read bytes) is reported
  alongside, since the two differ substantially and the distinction matters when the throughput
  figure is questioned.
- Evidence retention: new module config key `RestoreTestRetentionMonths` (default 12), overridable
  per run via `-RetentionMonths`; 0 keeps evidence forever. The cleanup only ever touches files
  matching this function's own naming pattern (`RestoreTest_*` AND extension `.txt`/`.html`), so
  pointing `-OutputPath` at a shared directory cannot delete unrelated files. It runs after the
  current evidence has been written, so a failing cleanup cannot cost the new report.

### Feature: Invoke-sqmRestoreTest — the backup to restore is determined automatically (Ola-ready)

- `-BackupFile` is now OPTIONAL. Without it the newest FULL backup is looked up automatically:
  msdb backup history first (Get-DbaDbBackupHistory -LastFull), directory scan as fallback.
  `-IncludeChain` restores the whole chain (last full + diff + subsequent logs) instead.
- This is what makes the recurring restore test usable with Ola Hallengren at all. Ola timestamps
  every backup file, so the fixed path baked into the job wrapper would have been dead after the
  next backup run - and possibly already deleted by Ola's @CleanupTime. New-sqmRestoreTestJob now
  omits `-BackupFile` from the generated wrapper unless one was explicitly given, so every run
  resolves the current backup itself.
- msdb is preferred because it reports the path SQL Server actually wrote, independent of Ola's
  @DirectoryStructure/@FileName. Verified on DEV01, whose structure is `<DB>\FULL\` - i.e. WITHOUT
  the server-name level Ola's default would produce - which is exactly why a scan with hardcoded
  assumptions is the wrong primary source.
- The scan exists for what msdb cannot answer: Ola's own sp_delete_backuphistory job purges the
  history, and a test running on a different instance than the backup has no history at all. It
  goes through Get-DbaFile (xp_dirtree on the instance), not Get-ChildItem - the backup files sit
  on the SQL Server's disk, not the executing machine. Get-DbaFile returns no timestamp, so
  ordering comes from the timestamp IN the file name; with Ola's `_FULL_yyyyMMdd_HHmmss` scheme
  lexicographic order equals chronological order. Files are grouped by that timestamp so a striped
  backup returns all its parts.
- `-IncludeChain` only works via msdb: the LSN relationship cannot be read off file names, so the
  scan can only ever return a full backup. It logs a warning and degrades to full-only rather than
  silently pretending a chain was tested.
- The evidence records which backup was used AND how it was found (`BackupSource`: BackupHistory /
  DirectoryScan / Parameter) - an auditor must be able to see which backup a measurement refers to.
- Verified end to end against a real Ola installation on DEV01: newest of two same-day fulls picked
  correctly, chain resolved as Full+Log, scan fallback picked the right file after the history was
  removed, and an unknown database fails with a clear message instead of a confusing restore error.

### Fix: Invoke-sqmRestoreTest — evidence claimed "komprimiert gelesen" for uncompressed backups

- The report printed the physical size with a hardcoded "(komprimiert gelesen)" note. Ola on DEV01
  writes uncompressed backups by default, so the evidence stated 213,08 MB "komprimiert gelesen"
  next to an identical logical size - a plainly false statement in a document that goes to auditors.
- Compression is now derived (physical < logical) and the note reads "unkomprimiert" accordingly.

### Feature: New-sqmRestoreTestJob — scheduled SQL Agent job for the recurring restore test

- Generates a wrapper under the module's jobs folder and creates an Agent job running
  Invoke-sqmRestoreTest, following New-sqmRestoreDatabaseJob's pattern (own arg-line builder with
  single-quote escaping rather than the private _CreateCmdExecJobStep helper, which appends
  `-Verbose -ContinueOnError` - parameters Invoke-sqmRestoreTest does not have - and quotes with
  double quotes, interpolating `$` in paths).
- Unlike New-sqmRestoreDatabaseJob (on-demand restore, deliberately unscheduled), a restore test is
  a recurring obligation, so this job IS scheduled: Monthly on the 1st at 02:00 by default,
  matching the usual audit cadence. `-ScheduleType Weekly/Daily`, `-NoSchedule` for manual starts.
  `-ScheduleDayOfMonth` is capped at 28 so the schedule also fires in February.
- A job run drops the test database by default (`-RemoveTestDatabase` is baked into the wrapper):
  an unattended recurring job would otherwise leave a full-size copy behind on every run until the
  volume fills up. `-KeepTestDatabase` opts out.
- `-SqlCredential` creates job/step/schedule from a workstation but is deliberately NOT embedded
  into the generated wrapper - the job runs under the SQL Agent service account's Windows identity;
  a password in a script on disk would be the wrong trade.
- The `RestoreTest_` prefix rule is validated at job-creation time, so an invalid
  `-TestDatabaseName` fails immediately instead of at the first scheduled run months later.
- The generated step uses `-Confirm:$false -EnableException -NoOpen`, so a failure makes the Agent
  job go red (a restore test that silently does nothing is worse than none: no evidence while
  everyone assumes the obligation is covered), and no browser is launched in a session-less context.

## [1.9.22.0] — 2026-07-14

### Fix: EventLog.SourceExists() SecurityException aborted the whole run under low-privilege accounts

- Verified New-sqmRestoreDatabaseJob + Invoke-sqmRestoreDatabase end to end as a real SQL Agent
  job on a standalone test instance (DEV01), running as NT SERVICE\SQLSERVERAGENT. The restore
  itself worked (export → restore → user re-import → orphan repair → owner=sa, data verified), but
  the run initially failed in the `begin` block with
  "Ausnahme beim Aufrufen von SourceExists ... Protokolle, auf die kein Zugriff moeglich war:
  Security" - a `System.Security.SecurityException`.
- Root cause: `[System.Diagnostics.EventLog]::SourceExists()` scans ALL event logs - including the
  Security log, which requires elevated rights - when the source does not yet exist. Under a
  low-privilege account (e.g. the SQL Agent service account running the function's own Agent job)
  that throws. In both `Invoke-sqmRestoreDatabase` (since 1.9.14.0) and `Repair-sqmAlwaysOnDatabases`
  the `SourceExists()` call sat OUTSIDE the try/catch (only the `New-EventLog` inside was guarded),
  so the exception aborted the entire operation. It only surfaced on machines where the
  `sqmAlwaysOn` event source did not already exist (on servers where a prior elevated run created
  it, `SourceExists()` returns immediately and never scans Security) - which is why it wasn't seen
  before on established production servers.
- Both functions now wrap the `SourceExists()`/`New-EventLog` block in try/catch. Event-log
  integration is best-effort; if the source can't be checked or created, a WARNING is logged and
  the restore/repair continues. The later `Write-EventLog` calls were already
  `-ErrorAction SilentlyContinue`.
- The other functions using `SourceExists()` (Compare-sqmAlwaysOnLogins, Compare-sqmAlwaysOnRoles,
  Sync-sqmLoginsToAlwaysOn, Invoke-sqmTempSysadminAction) already had it inside try/catch and were
  not affected.

### Fix: Get-sqmSpnReport — AlwaysOn-listener SPN check never actually ran (undefined $connParams)

- The AlwaysOn-listener SPN check queried the instance via `Invoke-DbaQuery @connParams`, but
  `$connParams` was never defined anywhere in the function - Get-sqmSpnReport is otherwise purely
  WMI/CIM/registry- and setspn-based and had no SQL-connection concept. The splat of a
  non-existent variable meant `Invoke-DbaQuery` was called without its mandatory `-SqlInstance`,
  always threw a parameter-binding error, and the surrounding try/catch swallowed it as a
  WARNING - so the entire "check AG listener SPNs" feature (documented in the function's help)
  had silently never worked.
- Added a `-SqlCredential` parameter and now build `$connParams` properly for the listener query:
  the SQL target is the host name for a default instance or Host\Instance for a named instance,
  with `-SqlCredential` forwarded when supplied. The block is guarded by a check for
  `Invoke-DbaQuery` (dbatools) and skips cleanly (with a VERBOSE note) when dbatools isn't present,
  since the core setspn-based report doesn't need it.

## [1.9.21.0] — 2026-07-14

### Feature: New-sqmRestoreDatabaseJob — generate an on-demand SQL Agent job for a restore

- New function that creates a SQL Agent job which runs `Invoke-sqmRestoreDatabase` with the given
  parameters baked into a generated wrapper script (same wrapper/CmdExec pattern as
  `New-sqmAlwaysOnRepairJob` / `New-sqmAutoLoginSyncJob`). Lets a restore run on the SQL server
  itself as the Agent service account instead of interactively from a remote workstation.
- Deliberately created **without a schedule** - a restore is on-demand, not recurring - so the job
  is started manually (`Start-DbaAgentJob`) or via the function's `-StartJob` switch.
- Mirrors the restore-relevant parameters of `Invoke-sqmRestoreDatabase` (`-BackupFile` /
  `-BackupFiles`, `-DatabaseName`, `-NewDatabaseName`, file-path overrides, `-BackupBeforeRestore`,
  `-NoUserExport`, `-KeepAlwaysOn`, `-AvailabilityGroupName`, `-WithNoRecovery`,
  `-ContinueWithNoRecovery`, `-ForceSingleUser`, `-NoRejoinAvailabilityGroup`) plus job-management
  parameters (`-JobName`, `-StepName`, `-Force`, `-StartJob`). The generated step uses
  `-Confirm:$false -EnableException` so a restore failure makes the Agent job fail visibly.
- Follows the module's existing job-auth convention: no SQL credential is embedded in the wrapper;
  the job connects to the target via the Agent service account's Windows identity (which must be
  sysadmin on the target, and on all replicas for an AG database).
- Registered in `FunctionsToExport` and the GUI category map (Backup & Recovery).

## [1.9.20.0] — 2026-07-14

### Fix: Invoke-sqmRestoreDatabase — UserExport failing after 1.9.19.0's working-instance change

- Found live while testing 1.9.19.0 against an AG database run directly on the Primary:
  `Export-DbaUser` failed with a generic SMO "exception occurred while trying to enumerate the
  collection" / "exception occurred while executing a Transact-SQL statement" error that did not
  happen before that change.
- Suspected cause: `AvailabilityGroup.PrimaryReplicaServerName` can report the AG replica under a
  different string form than the `-SqlInstance` value the caller passed in (FQDN vs short name,
  different casing) even when it is the exact same machine - a pure formatting difference that can
  still break Kerberos delegation for the permission-enumeration queries `Export-DbaUser` needs.
  Since 1.9.19.0 started using that resolved name (`$workInstance`) instead of the caller's
  original string for every operation, this surfaced for the first time.
- The resolved primary name is now compared to `-SqlInstance` by short hostname (case-insensitive,
  domain suffix stripped) rather than exact string equality; when they refer to the same machine,
  the caller's original `-SqlInstance` string is kept for `$workInstance` instead of substituting
  the AG-reported name, avoiding the format mismatch entirely.
- Added an unconditional DEBUG log line recording both raw strings compared, so a recurrence gives
  concrete evidence instead of requiring another guess.

## [1.9.19.0] — 2026-07-14

### Fix: Invoke-sqmRestoreDatabase — every operation now always targets the Primary for an AG database

- Restructured so the "working instance" for a run is resolved exactly once, right after AG
  detection, instead of being decided ad hoc (and inconsistently) at each step:
  - For an AG-managed database, the working instance is always the AG's Primary replica
    (`AvailabilityGroup.PrimaryReplicaServerName`) - restoring or altering a database against a
    Secondary was never meaningful. Previously, `Restore-DbaDatabase` and every step downstream of
    it (user import, orphan-user repair, stale-login removal, owner assignment, the MULTI_USER
    revert) ran against whatever instance the function happened to be called with, which only
    worked by coincidence when that happened to be the Primary.
  - For a non-AG database, the working instance is simply the given `-SqlInstance` - unchanged.
  - AG membership/topology itself is still discovered via the given `-SqlInstance` (that view is
    available cluster-wide from any replica), but everything else - the database-exists/
    already-single-user check, the optional pre-restore backup, user export, single-user mode, the
    restore, and all post-restore cleanup - now consistently uses the resolved working instance.
- `-BackupBeforeRestore` no longer excludes AG-managed databases. It now behaves identically
  whether or not the database is AG-managed, always running against the working instance -
  previously it silently did nothing for an AG database regardless of whether the switch was
  passed, which was confusing.
- The temporary PBM policy disable/re-enable (around user export/import) now also targets the
  working instance, for the same reason - it needs to apply wherever the actual DDL runs.

## [1.9.18.0] — 2026-07-14

### Fix: Invoke-sqmRestoreDatabase — replaced the 1.9.17.0 fallback with the actual root-cause fix

- The `$primaryInstance` null bug fixed in 1.9.17.0 was patched with a fallback rather than fixed
  at the source. Root cause: primary-replica detection filtered `Get-DbaAgReplica`'s results by
  `Role -eq 'Primary'`, but that per-replica `Role` value can transiently report something other
  than exactly `'Primary'` (e.g. `'Resolving'`), so the filter can come back empty. This had
  always been a latent bug in the original code - it just never surfaced when the function
  happened to be run directly against the actual primary replica, which was the case for every
  prior successful use of this function. It only got hit once a run went through a path where
  that wasn't guaranteed.
- Replaced the whole `Get-DbaAgReplica | Where-Object Role -eq 'Primary'/'Secondary'` pattern
  (used both to determine the primary in the AG-removal step and to find secondaries for the
  seeding-mode check in the rejoin step) with `AvailabilityGroup.PrimaryReplicaServerName` - a
  dedicated SMO property on the AG object itself, and the authoritative source for "which replica
  is primary" rather than something inferred from possibly-transient per-replica state. Secondaries
  are now simply "every replica whose name isn't the primary", removing the dependency on `Role`
  matching an exact string entirely.

## [1.9.17.0] — 2026-07-14

### Fix: Invoke-sqmRestoreDatabase — rejoin failed with "Cannot bind parameter 'SqlInstance' because it is null"

- Found live while testing 1.9.16.0: if `Get-DbaAgReplica` didn't return a replica with
  `Role -eq 'Primary'` (e.g. AG mid-transition, or SMO reporting a non-'Primary' role like
  'Resolving'/'Unknown' at query time), `$primaryReplica` was `$null`, and
  `$primaryReplica.Name -ne $SqlInstance` evaluated true (comparing `$null` to a real string),
  so `$primaryInstance` was set to `$null` instead of falling back to the connected instance.
  Every later AG operation using `$primaryInstance` - including the rejoin step - then failed with
  "Cannot bind parameter 'SqlInstance' because it is null".
- `$primaryInstance` can no longer end up `$null`: if the primary replica can't be positively
  identified, it now falls back to the connected `$SqlInstance` with a clear WARNING logged,
  instead of crashing on a null-parameter bind.

## [1.9.16.0] — 2026-07-14

### Fix: Invoke-sqmRestoreDatabase — AG rejoin could still be skipped by a later cleanup-step failure

- Traced through the "was AG member at start -> does it get rejoined" path end to end. In the
  normal case it already worked, but found a gap: with `-EnableException`, if any of the
  non-critical post-restore cleanup steps (6-9: user re-import, orphan-user repair, stale
  Windows-login removal, owner assignment) threw, the exception propagated straight past the AG
  rejoin step (10) to the outer catch, so a database that was successfully restored could still
  end up left outside the AG with no rejoin attempt at all.
- Moved the AG-rejoin step into the function's `finally` block, gated by a new `$restoreSucceeded`
  flag (set only once the restore itself has actually completed). `finally` in PowerShell always
  runs even when an exception is rethrown from `catch`, so the rejoin is now guaranteed to be
  attempted whenever the database was AG-managed and the restore succeeded - regardless of what
  happens in the cleanup steps afterward. (If the restore itself failed or never ran,
  `$restoreSucceeded` stays false and rejoin is correctly skipped, since attempting to add a
  possibly broken/missing database back into the AG would be wrong.)
- Fixed an adjacent bug this reshuffle made more likely to hit: `$finalDbName` was only ever
  assigned at the start of the restore step, so if the function failed earlier (e.g. AG removal)
  after `$wasSingleUser` was already set (possible since 1.9.14.0's already-SINGLE_USER-at-start
  check runs even earlier), the `finally` block's MULTI_USER revert referenced `$null` and would
  have produced a broken `ALTER DATABASE [] SET MULTI_USER;`. `$finalDbName` now defaults to
  `$DatabaseName` from the start of the run.

### Feature: Invoke-sqmRestoreDatabase — a restored database must always end up on AlwaysOn

- Policy change: previously, a database that was NOT an AG member before the restore was always
  left standalone afterward, even on an instance that has an AG - AG membership only ever
  happened for databases that were already AG members (or via the new `-AvailabilityGroupName`
  override from earlier in 1.9.14.0). That's backwards for an environment where every database on
  an AG-capable instance must be on AlwaysOn, including a database being restored/deployed there
  for the very first time.
- The AG-membership check (previously nested inside "if the database already exists") now always
  runs, so it also applies to a brand-new database name that has never existed on the instance
  before - not just to databases that already existed standalone. When the database is not
  currently an AG member and `-AvailabilityGroupName` wasn't given: if the instance has exactly
  one Availability Group, the restored database is automatically added to it (with seeding); with
  zero AGs there's nothing to join and it correctly stays standalone; with more than one AG the
  run aborts and requires `-AvailabilityGroupName` to disambiguate, rather than guessing.
- `-KeepAlwaysOn` now doubles as the deliberate opt-out for this auto-join, for a restore that must
  genuinely stay standalone (e.g. a scratch/test copy) even though the instance has an AG.

## [1.9.15.0] — 2026-07-14

### Feature: Get-sqmSpnReport — copy-paste-ready setspn commands + clipboard hand-off for the AD team

- Each per-instance report now includes a clean, comment-free "commands only" block (just the
  missing `setspn -S` commands plus a trailing `setspn -L` verification command) that can be
  selected and copied as-is, in addition to the existing annotated command list.
- Across all computers/instances processed in a single call, every missing-SPN command is now
  also collected into one dedicated hand-off file (`SpnReport_SetSpnCommands_<Timestamp>.txt`)
  and copied directly to the Windows clipboard (`Set-Clipboard`) - ready to paste straight into an
  email or ticket for the AD team, with `setspn -L` check commands for every affected (deduped)
  account appended at the end. Clipboard failures (e.g. non-interactive session) are logged as a
  WARNING without blocking the run; the file is still written either way.

## [1.9.14.0] — 2026-07-14

### Fix: Invoke-sqmRestoreDatabase — AG rejoin/reseed could be silently lost after a partial failure

- Follow-up to 1.9.13.0: rejoin was still not happening in practice for a database that a
  *previous, incompletely finished* run had already removed from the AG. Root cause: AG
  membership is auto-detected live at the start of the run (`Get-DbaAgDatabase`); once a database
  has actually been removed from the AG, it no longer shows up as an AG member, so a retry would
  silently skip secondary cleanup and the rejoin/reseed step entirely - with no error, since as
  far as the function could tell, it was never an AG database to begin with.
- Added `-AvailabilityGroupName` to force AG-aware handling regardless of current live
  membership, for exactly this retry scenario (or restoring a brand-new database straight into an
  existing AG). The AG-removal step now tolerates the database already not being a member (skips
  `Remove-DbaAgDatabase` gracefully) while still cleaning up secondaries and performing the
  rejoin/reseed at the end.
- The rejoin step now always writes to the Windows Application Event Log (source "sqmAlwaysOn",
  same source `Repair-sqmAlwaysOnDatabases` already creates) on both success and failure, so a
  failed reseed is visible to monitoring/alerting even if nobody inspects the returned result
  objects - this is exactly the kind of failure that must never go unnoticed.
- Added an unconditional trace log line before the rejoin decision (AG-membership/KeepAlwaysOn/
  NoRejoinAvailabilityGroup state) so a future "why didn't it rejoin" question can be answered
  from the log instead of guessing.
- Fixed a related gap in the 1.9.13.0 single-user reordering: it only accounted for single-user
  mode that *this function itself* set in an earlier run. If the database was already found in
  SINGLE_USER/RESTRICTED_USER mode when the run starts (e.g. left over from a previous interrupted
  restore) with another session holding the one connection slot, `Export-DbaUser` would still fail
  immediately with the same "database is already open and can only have one user at a time"
  error, since it can't get a connection either. The database is now checked via
  `$targetDb.UserAccess` immediately after connecting and, if not `Multiple`, reset to MULTI_USER
  right away (disconnecting whatever was holding it) before anything else runs.

## [1.9.13.0] — 2026-07-14

### Fix: Invoke-sqmRestoreDatabase — AG secondaries not seeded, Export-DbaUser single-user conflict

- Rejoining the AG after a restore (which is what triggers `Add-DbaAgDatabase`'s automatic
  seeding of the secondaries) was gated behind an opt-in `-RejoinAvailabilityGroup` switch, so by
  default a restored AG database was left standalone and the secondaries never got the database
  back at all. Replaced with `-NoRejoinAvailabilityGroup`: rejoining (and therefore reseeding the
  secondaries) is now the default for any database that was removed from an AG for the restore.
- Fixed `Export-DbaUser` failing with "Database '\<db\>' is already open and can only have one user
  at a time" (surfaced as a WARNING, silently producing an incomplete/empty user export). The
  database was being switched to `SINGLE_USER` *before* the user export step, but `Export-DbaUser`
  opens its own SMO connection to script out users/permissions, which collides with single-user
  mode. Single-user is now applied after the user export instead, right before the AG-removal/
  restore steps that actually need it.
- Corrected the AlwaysOn-Betriebs-Tools.md description, which incorrectly claimed `-KeepAlwaysOn`
  triggers AG rejoin+reseeding after restore (it actually aborts the restore if the database is
  still an AG member).

## [1.9.12.0] — 2026-07-14

### Feature: Compare-sqmServerConfiguration — per-login database mapping/roles, instance default language

- `-CompareLogins` now also compares, per login, which databases it is mapped into as a database
  user and which `db_*` roles it holds there (via `Get-DbaDbUser` + `Get-DbaDbRoleMember`) - the
  standard post-migration login check beyond just the server-level SID/default-DB/roles
  comparison already added in 1.9.11.0. A database where the mapping is missing entirely on one
  side is Critical (broken access); a role-set difference where both sides are mapped is Warning.
  Reported as one summary row per affected login, listing only the databases that actually
  differ.
- Instance property comparison now also includes the server's default language and default
  full-text language configuration (`sys.configurations` 'default language' /
  'default full-text language', via SMO `Configuration.DefaultLanguage` /
  `DefaultFullTextLanguage`), complementing the already-existing per-login default language check.

## [1.9.11.0] — 2026-07-14

### Feature: Compare-sqmServerConfiguration — Logins, migration-relevant objects, HTML report

- `Compare-sqmServerConfiguration` previously only diffed a handful of sp_configure/instance
  properties and (optionally) database name/owner/recovery model/collation, and returned raw
  objects with no report. Extended for post-migration verification:
  - New `-CompareLogins` switch: compares server logins between Source/Target (existence, SID,
    default database/language, disabled state, server-role membership, and password hash for SQL
    logins), with `-IncludeSystemLogins`, `-Login`, `-ExcludeLogin` filters matching the
    conventions of `Compare-sqmAlwaysOnLogins`.
  - New `-IncludeMigrationObjects` switch: compares Linked Servers, Credentials, SQL Agent Jobs,
    Endpoints, and Database Mail profiles between the two instances.
  - Instance property comparison extended with `ProductLevel`, `HostPlatform`, `IsClustered`,
    `IsHadrEnabled`, `XpCmdShell`, `ClrEnabled`, `ErrorLogPath`, `MasterDBPath`.
  - Every finding now carries a `Status` (OK/Warning/Critical) — missing logins/objects and SID or
    password-hash mismatches are Critical, most config drift is Warning.
  - Added TXT + HTML report output (shared `ConvertTo-sqmHtmlReport` theme) with `-OutputPath`,
    `-NoOpen`, `-NoReport`, auto-opened like the other Compare-* functions.
  - Fixed a latent bug in `-CompareDatabases`: the system-database filter checked
    `-not $_.IsSystemObject`, but the helper's returned object never carried that property (always
    `$null`), so master/model/msdb/tempdb were never actually excluded from the comparison.

### Feature: Set-sqmSsasDeploymentMode

- New function to correct an SSAS instance that was installed with the wrong SERVERMODE
  (Tabular vs. Multidimensional). Locates `msmdsrv.ini` via the service command line, backs it
  up, and updates the `<DeploymentMode>` element (0 = Multidimensional, 2 = Tabular), optionally
  restarting the service. Refuses to proceed when existing database folders are found under the
  instance's Data directory (the two modes use incompatible storage formats) unless `-Force` is
  passed. Supports `-WhatIf`/`-Confirm`.

## [1.9.9.1] — 2026-07-12

### Fix: Get-sqmCertificateReport always reported "Database Master Key: FEHLT"

- The DMK-encryption-status query selected `is_master_key_encrypted_by_server` from
  `sys.symmetric_keys`, but that column actually lives on `sys.databases` - the query always
  failed silently (caught by `-ErrorAction SilentlyContinue`), so `HasDatabaseMasterKey` and
  `DmkEncryptedBySmk` were always `$false` regardless of the real server state. Found while
  generating demo reports against DEV01 for the website. Fixed by joining `sys.symmetric_keys`
  (existence/modify_date) with `sys.databases` (encryption flag).

## [1.9.9.0] — 2026-07-12

### Feature: HTML reports for sysadmin/AD audit functions

- Added HTML report output (same shared theme/helper as the previous release) to
  `Get-sqmSysadminAccounts`, `Get-sqmADGroupMembers`, `Get-sqmADGroupMembersRecursive`, and
  `Get-sqmADMemberGroups`. The three AD group functions gained a new `-NoOpen` switch and now use
  `Invoke-sqmOpenReport` for consistency (HTML takes precedence when auto-opening).

## [1.9.8.0] — 2026-07-12

### Feature: HTML reports for management-facing functions

- Added HTML report output (dark "sqmSQLTool" theme via the existing `ConvertTo-sqmHtmlReport`
  helper, status-colored ok/warn/crit cells) to 8 reporting functions that previously only wrote
  TXT/CSV: `Get-sqmBlockingReport`, `Get-sqmDatabaseHealth`, `Get-sqmDistributedAgHealth`,
  `Get-sqmServiceBrokerHealth`, `Get-sqmCertificateReport`, `Export-sqmAlwaysOnConfiguration`,
  `Get-sqmSpnReport`, `Get-sqmDeadlockReport`. `Get-sqmServiceBrokerHealth` and
  `Get-sqmCertificateReport` gained an `-NoOpen` switch and now use the shared
  `Invoke-sqmOpenReport` helper instead of `notepad.exe`/no auto-open, for consistency with the
  rest of the module (HTML takes precedence over TXT when opening).

## [1.9.7.0] — 2026-07-12

### Feature: Find-sqmADUser

- New public function `Find-sqmADUser`: searches Active Directory for user accounts by a
  SamAccountName wildcard pattern (e.g. `so_*` for service accounts). RSAT (`Get-ADUser -Filter`)
  path with automatic LDAP/ADSI fallback when the ActiveDirectory module is unavailable, matching
  the existing dual-path pattern used by `Get-sqmADAccountStatus` and `Get-sqmADGroupMembers`.

## [1.9.6.0] — 2026-07-08

### Docs: translate CHANGELOG history to en-US

- All 49 historical version entries (1.3.0.0 through 1.9.5.0) translated from de-DE to en-US.
  Version numbers, dates, function names, code identifiers and error message text left
  unchanged; only prose translated.

## [1.9.5.0] — 2026-07-08

### Docs: translate comment-based help to en-US

- `Get-sqmDiskBlockSize`, `New-sqmRandomSaPassword`: comment-based help (SYNOPSIS, DESCRIPTION,
  PARAMETER, EXAMPLE, NOTES) translated from de-DE to en-US. No logic changes.

## [1.9.4.0] — 2026-07-08

### Feature: plain-language search in Show-sqmToolGui

Colleagues who can't remember function names can now type a sentence into the search box
instead of a wildcard, e.g. "restore a database" or "disk is full".

- Input without `*`/`?` is scored against name, Synopsis, Description and parameter names of
  every function (a name match is weighted much higher than a match in the body text) and shown
  as a ranked "Best matches" list instead of grouped by category.
- New `Public/nlp-synonyms.ps1`: a small, extensible keyword table for colloquial wording that
  doesn't appear verbatim in the help text (e.g. conjugations like "restoren").
- Plain wildcard/name behaviour is unchanged; nothing is ever run automatically - selecting a
  match feeds into the existing parameter/preview/run flow.

## [1.9.3.0] — 2026-07-03

### Fix: AlwaysOn propagation was missing / not reliable

**Problem reported:** jobs were missing on secondary replicas; `sqm_BackupExclude` changes
(IsActive/Reason, set via `Show-sqmBackupExcludeForm`) never reached the secondaries.

- **Fix `New-sqmOlaUsrDbBackupJob`**: the AlwaysOn job propagation at the end of the function only
  checked `JobStatus -eq 'Created'`. On every subsequent run (job already exists on the primary ->
  `JobStatus = 'Updated'` or `'AlreadyExists'`) the condition became `$false` and propagation to
  the secondaries **stopped entirely** - secondaries permanently lacked the jobs (or any later
  changes, e.g. changed schedules) after the very first run. It now propagates on `'Created'`,
  `'Updated'` AND `'AlreadyExists'` (New-sqmOlaUsrDbBackupJob is idempotent on the secondary via
  `-Update` anyway).
- **Fix `Sync-sqmBackupExcludeTable`**: the AlwaysOn propagation only recursively called
  `Sync-sqmBackupExcludeTable` on each secondary - that only detects NEW/deleted databases
  locally there, but **never** transfers the `IsActive`/`Reason` values set by the admin on the
  primary. The DDL trigger (`Register-sqmBackupExcludeTrigger`) only covers
  CREATE_DATABASE/DROP_DATABASE, also without value propagation. Result: an exclusion decision
  set via the GUI **never** reached the secondaries, not even via the periodic sync job. Fix:
  after the structural reconciliation, the primary's current data is now additionally
  transferred to every secondary via `MERGE` (IsActive/Reason). Verified on DEV02 (MERGE logic
  tested against a mock table: changes correctly applied, new rows inserted, rows not present in
  the primary list left untouched, quote escaping in `Reason` correct). Real AlwaysOn propagation
  itself could not be verified end-to-end on DEV02 (no AG present there).

## [1.9.2.0] — 2026-07-03

### Enhancement

**`Get-sqmSaLogin`** — now exported (previously private)
- Same reason as `Invoke-sqmLogging` (see 1.9.1.0): `sqmPartitionTool`'s job-creation functions
  (`New-sqmPartitionExtendJob`, `New-sqmPartitionRetentionJob`) reuse the same SA login lookup as
  the existing `New-sqmOla*Job` functions instead of duplicating it.

## [1.9.1.0] — 2026-07-03

### Enhancement

**`Invoke-sqmLogging`** — now exported (previously private)
- Reason: the new sibling project `sqmPartitionTool` (a standalone module,
  `RequiredModules = @('dbatools','sqmSQLTool')`) is meant to reuse the established logging
  instead of duplicating it. Private functions aren't visible to other modules even with a
  declared module dependency - `Invoke-sqmLogging` had to be added to `FunctionsToExport` for
  that.
- No behavior change for sqmSQLTool itself; a pure visibility extension for cross-module use.

## [1.9.0.0] — 2026-07-02

### New function

**`Compare-sqmAlwaysOnRoles`** — server role comparison within an AlwaysOn AG
- AlwaysOn only replicates the databases, not `master` - server principals (logins) *and* their
  server role membership (sysadmin, dbcreator, securityadmin, and from SQL Server 2022 also
  custom server roles) are not kept in sync automatically. After a failover, a login on the new
  primary might no longer be sysadmin (or conversely have too many rights) without this having
  been noticed before.
- Diagnostic sibling of `Compare-sqmAlwaysOnLogins` (there: login existence/attributes; here:
  role membership). Same pattern: AG/replica resolution, system login filter,
  `-Login`/`-ExcludeLogin`, `-OnlyDifferences`, TXT/HTML report, `-FailOnDrift` (Windows Event
  Log, source `sqmSQLTool`, EventId **9010** - the first free number, 9001-9009 were already
  taken).
- Status evaluation: Critical if a login is missing on a replica OR `sysadmin` membership
  differs (the highest-privilege role); Warning for any other differing role; OK when the role
  set is identical.
- Database roles are deliberately not part of the comparison (they live inside the replicated
  database, so they're structurally unlikely to diverge).
- Verified on DEV02: role query returns correct data including `is_fixed_role` (SQL Server 2022)
  and an actually present custom server role; the "no AG found" path was cleanly tested (DEV02
  has no AlwaysOn group, so a real multi-replica comparison could not be verified end-to-end).

## [1.8.19.0] — 2026-07-02

### Bugfix (critical)

**jobs/Sync-Job.ps1** — login loss in unattended agent runs due to `-Force`
- In the SQL Agent job, `Sync-Job.ps1` called `Sync-sqmLoginsToAlwaysOn -Force`. For logins that
  already exist, `-Force` causes DROP + CREATE (not ALTER, see 1.8.18.0). If CREATE then fails
  (policy, something transient, AD latency, etc.), the login is gone entirely instead of merely
  not updated - in the unattended agent context Uwe confirmed the actual loss of several logins;
  manual runs without `-Force` went unnoticed.
- Fix: the agent job now calls `-Force:$false` - only logins missing on the secondaries are
  added, existing ones are left untouched (DROP is no longer possible). `-BackupLogins` removed
  (it was only active together with `-Force` anyway, see `if ($BackupLogins -and $Force)` in
  Sync-sqmLoginsToAlwaysOn.ps1).
- Deliberate trade-off: password/attribute drift on already-existing logins is no longer
  propagated by the automatic sync job. For deliberate, manual updates of existing logins,
  `Sync-sqmLoginsToAlwaysOn -Force -BackupLogins` remains available (the function's default for
  `-Force` is unchanged at `$true`; only the agent job was switched).

## [1.8.18.0] — 2026-07-02

### Bugfix

**`Copy-sqmLogins`** — narrowed the policy-disable window to just the actual copy call
- Background: `Sync-sqmLoginsToAlwaysOn` failed in certain customer environments with "Policy 'New
  Login_Enforce Passwort Policy' has been violated". `Copy-sqmLogins -Force` (default `$true`)
  passes `-Force` through to dbatools' `Copy-DbaLogin`, which does DROP + CREATE instead of ALTER
  for logins that already exist - every sync run therefore triggers a real `CREATE_LOGIN` event,
  which the PBM policy checks.
- The policy used to be disabled right at the very start (before connect, auth-mode check
  including a possible service restart, AD check) and only re-enabled at the very end (after
  orphan repair) - an unnecessarily large window for a security-relevant policy.
- Fix: introduced `_DisablePolicy`/`_EnablePolicy` helper functions and wrapped them tightly
  around the `Copy-DbaLogin` call (disable immediately before, enable in a dedicated `finally`
  immediately after). Connect/auth-mode check/AD check now run BEFORE the disabled window,
  orphan repair AFTER re-enabling. Verified on DEV02: order is now AuthModeCheck -> PolicyDisable
  -> CopyLogin -> RepairOrphanUsers (previously: PolicyDisable first of all).
- No behavior change with `-DisablePolicy $false` or when no `DefaultPolicy` is configured
  (still "Skipped", no disabling).

## [1.8.17.0] — 2026-07-02

### Bugfix

**Docs/_gen-reference.ps1** — mojibake bug when run under Windows PowerShell 5.1
- `Get-Content $file -Raw` (without `-Encoding UTF8`) read `sqmSQLTool-reference.html` (no BOM)
  under PS 5.1 using the system ANSI code page instead of UTF-8. Multi-byte characters (e.g.
  "─", emoji) were thereby decoded incorrectly and permanently corrupted as broken UTF-8
  (mojibake) when written back.
- Fix: added `-Encoding UTF8`. Tested under PS 5.1 and PS 7 - reference.html stays unchanged in
  content on regeneration (143 functions, cards/nav/overview in sync), no more mojibake.
- `sqmSQLTool-reference.html` itself was already up to date (today's docstring changes only
  touched `.DESCRIPTION`/`.PARAMETER`, which this generator doesn't read - only `.SYNOPSIS` and
  `.EXAMPLE` flow into the reference).

## [1.8.16.0] — 2026-07-02

### Docs

**Docs/sqmSQLTool_Anwender-Kurzanleitung.docx** — new end-user guide
- A standalone document for end users of `Show-sqmBackupExcludeForm` (not administrators):
  opening the program, the UI/columns explained, including/excluding a database, "all
  active/inactive", the new length warning from 1.8.14.0, orphaned entries, important notes.
- Screenshot placeholder (dashed border) in the "The interface" section - to be filled in
  manually.

## [1.8.15.0] — 2026-07-02

### Docs

**Docs/sqmSQLTool_Admin-Kurzanleitung.docx** — added a simple version for Part 1
- So far, "Part 1: setting up the backup exclusion list" only described the four manual
  individual steps (sync, permission, GUI, trigger).
- New box "Simple version (recommended, from v1.8.8)" before the detailed instructions: a single
  call `New-sqmOlaUsrDbBackupJob -SqlInstance "SQL01" -Full -Log -UseExcludeTable` handles step 1
  (sync) and step 4 (DDL trigger) automatically. Step 2 (group permission) and step 3 (ongoing
  GUI maintenance) remain separate. The detail heading was updated accordingly to "In detail: the
  four individual steps (manual, optional)".

## [1.8.14.0] — 2026-07-02

### Enhancement

**`Show-sqmBackupExcludeForm`** — warning display for the length of the exclusion list
- New status strip below the toolbar shows live the number of deselected (IsActive=0) databases
  and the resulting character length of the `-DatabaseName` exclusion list.
- Reason: Ola's `DatabaseBackup` outputs `@Databases` as part of a `RAISERROR('%s',...)` line;
  the `%s` parameter is truncated at 2047 characters, which can make subsequent real error
  messages disappear from the job history (see the 1.8.11.0 incident on BLBNBGFATDBA3).
- Yellow warning from 1500 characters, red error display from 1900 characters. Updates on load
  and on every checkbox toggle.

## [1.8.13.0] — 2026-07-02

### Bugfix (critical)

**`New-sqmOlaUsrDbBackupJob`** — IsActive polarity in the exclude query was inverted
- The query fixed in v1.8.11.0 filtered on `e.IsActive = 1` to build exclusions. The actual
  meaning of `IsActive` in `sqm_BackupExclude`: `IsActive=1` means "this database should be
  backed up" (default for newly discovered databases, see `Sync-sqmBackupExcludeTable`),
  `IsActive=0` means "don't back up". So `WHERE IsActive = 1` excluded exactly the databases
  that should be backed up and backed up the ones explicitly deactivated (`IsActive=0`) -
  polarity completely inverted.
- Fix: filter corrected to `e.IsActive = 0`.
- Verified on DEV02: a real FULL run now backs up exactly the 9 databases with `IsActive=1`
  (`AlwaysOnTest, amazon, DeadlockCollector, dtcSN, OperationsManagerDW, pdRessourcen,
  ReportServerTempDB, Solutioninfo, SolutioninfoSTA`) and correctly skipped the 3 with
  `IsActive=0` (`SSISDB, TestDB, ReportServer`).
- `Sync-sqmBackupExcludeTable` (default `IsActive=1` for new databases) was correct from the
  start and did NOT need to be changed - the bug was solely in the read direction of this one
  query.

## [1.8.12.0] — 2026-07-02

### Bugfix

**`New-sqmOlaUsrDbBackupJob`** — an explicit `-BackupDirectory` was being overwritten
- Previously, `\Usr-db` was appended to EVERY resolved backup path, even when the caller had
  explicitly passed `-BackupDirectory` as a complete target path. Fix: `\Usr-db` is now only
  appended to automatically resolved paths (registry / `sqlSrv.BackupDirectory` / default); an
  explicitly set `-BackupDirectory` is used unchanged as the target path.
- Verified on DEV02: `-BackupDirectory "C:\Temp\ExplicitTestPath"` results in exactly this path
  without a suffix.

## [1.8.11.0] — 2026-07-02

### Bugfix

**`New-sqmOlaUsrDbBackupJob`** — exclude prefix `!` was never valid Ola syntax
- Root cause of a real production incident (BLBNBGFATDBA3, `DatabaseBackup` job failed): the
  `!` prefix for exclusions introduced in v1.8.6.0 (`USER_DATABASES,!db1,!db2`) is never
  evaluated anywhere by Ola Hallengren's `MaintenanceSolution.sql` - it only recognizes `-db1`
  as an exclude marker (`DatabaseItem LIKE '-%'`). All `!` entries were therefore interpreted as
  positive (non-existent) database names: exclusions never took effect, and the resulting long
  "do not exist" warning list blew past the 2047-character limit of `RAISERROR('%s', ...)`,
  which made the actual error message invisible in the job history.
- Fix: prefix corrected to `-`. Additionally added a filter `EXISTS (SELECT 1 FROM
  sys.databases ...)`, so only databases that actually exist on the respective instance are
  added to the exclude list - prevents the "do not exist" list from growing again in a
  `sqm_BackupExclude` table maintained across instances.
- Verified on DEV02: a complete FULL backup run through the newly generated procedure, 0 "do not
  exist" messages, all active exclusions correctly skipped.

## [1.8.10.0] — 2026-07-02

### Bugfix

**`Show-sqmBackupExcludeForm`** — job details in the info panel correct again
- `Load-JobInfo` used to parse `@Databases`, `@Directory` etc. from the step command. After the
  switch to the procedure architecture (v1.8.7) the step only contains
  `EXEC master.dbo.[sqm_Run_...]` - the parameters live in the procedure body.
- Fix: extract the proc name from the step command via regex, then query
  `OBJECT_DEFINITION()` and parse it from there. Falls back to the step command for older jobs
  without a procedure.
- `@Databases` in ExcludeTable mode is now read from the `DECLARE` statement (instead of from
  `@Databases = @Databases` in the EXECUTE call).

## [1.8.9.0] — 2026-07-01

### Bugfix

**`New-sqmOlaUsrDbBackupJob`** — fixed three runtime errors
- `CREATE/DROP PROCEDURE master.dbo.[name]` was invalid SQL (database prefix not allowed in DDL
  statements). Fix: prefix removed; `-Database master` on the Invoke-DbaQuery connection sets
  the context correctly.
- `Set-DbaAgentJobStep -StepId` doesn't exist in the dbatools parameter set. Fix: uses
  `-StepName` (backup jobs: `"DatabaseBackup $StepSuffix"`, sync job:
  `'Sync sqm_BackupExclude'`).

## [1.8.8.0] — 2026-07-01

### Enhancements

**`New-sqmOlaUsrDbBackupJob`** — new defaults + auto-setup with -UseExcludeTable
- The default call without -Full/-Diff/-Log now automatically creates FULL + LOG (instead of an
  error). Info message in the log.
- Default FULL: 21:15, EveryDay (previously 20:00 / Sunday).
- Default LOG: every 15 minutes, EveryDay (previously once at 00:00).
- With -UseExcludeTable (primary only): automatically calls Sync-sqmBackupExcludeTable +
  Register-sqmBackupExcludeTrigger. Admin setup is reduced to a single call.

## [1.8.7.0] — 2026-07-01

### Enhancement

**`New-sqmOlaUsrDbBackupJob`** — helper procedure in master instead of inline T-SQL in the job step
- Change: the job step now only contains `EXEC master.dbo.[sqm_Run_{JobName}]`. The actual
  backup code is created as a stored procedure in master. The proc name is derived from the job
  name (special characters → underscore). Result in the Agent window: the job step is readable
  at a glance. The procedure is freshly DROP+CREATE'd on every call (including `-Update`). On
  AlwaysOn propagation, the secondaries also get their own proc.

## [1.8.6.0] — 2026-07-01

### Bugfix

**`New-sqmOlaUsrDbBackupJob`** — fixed UseExcludeTable job step SQL
- Fix: the job step used `@ExcludeDatabases` as an Ola parameter - this doesn't exist. Ola's
  `DatabaseBackup` only knows `@Databases` with `!`-prefix syntax for exclusions
  (`USER_DATABASES,!db1,!db2`). Removed dynamic SQL via `sp_executesql`; the step now directly
  builds `@Databases = @Databases + ',' + @Exclusions`.
- Fix: `FOR XML PATH ... .value()` in the agent job step failed with a QUOTED_IDENTIFIER error
  when the session option wasn't set. Added `SET QUOTED_IDENTIFIER ON;` at the start of the step
  SQL.

## [1.8.5.0] — 2026-07-01

### Enhancements

**`New-sqmOlaUsrDbBackupJob`**
- New: parameter `-CreateSyncJob` (`[bool]`, default `$true`).
  When `-UseExcludeTable` is active, a SQL Agent job is automatically created
  (`sqm BackupExclude - SYNC` by default, or using a customer-specific job-name prefix where one
  is configured). The job runs every 30 minutes via a `pwsh` CmdExec step and calls
  `Sync-sqmBackupExcludeTable -SqlInstance '.'`. Ensures `IsActive` changes from
  `Show-sqmBackupExcludeForm` are propagated to all AG secondaries without manual intervention.
  The job is updated on `-Update`; with `-CreateSyncJob $false` it is not created. Job name is
  derived from the configured job-name prefix (a customer-specific prefix is reused where set,
  otherwise the standard prefix applies). AG propagation: secondaries also get the sync job
  (recursive call with `CreateSyncJob = $CreateSyncJob` set).

**`New-sqmOlaUsrDbBackupJob`** — fixed a configuration bug (v1.8.4.0)
- Fix: `Set-sqmConfig` previously wrote the entire `$globalConfig` to `config.json`, which meant
  that on machines using a customer-specific job-name prefix, the OlaHH job names from an earlier
  default-prefix session could overwrite the customer-specific names. Fix (A): `Set-sqmConfig`
  now only saves explicitly passed keys (merge). Fix (B): in `sqmSQLTool.psm1`, `config.json` is
  loaded before the customer-specific configuration block - the customer-specific override always
  wins.

## [1.8.3.0] — 2026-06-29

### Bugfixes & enhancements

**`Sync-sqmLoginsToAlwaysOn`**
- Fix: primary replica detection no longer fails when run on secondary instances.
  `sys.dm_hadr_availability_replica_states.role_desc` returns NULL/RESOLVING when queried from a
  secondary - switched to `sys.dm_hadr_availability_group_states.primary_replica`, which contains
  the current primary on every replica.
- Fix: a `Write-EventLog` error (AccessDenied) leaked to the console because the setter throws a
  non-terminating exception that `catch { }` doesn't catch. Added `-ErrorAction SilentlyContinue`
  (EventId 9002 / 9003).

**`Invoke-sqmCollationChange`**
- Fix: removed a `PropertyAssignmentException` on `ProcessStartInfo.CreateNoNewWindow = $true`.
  The property can't be set when `UseShellExecute` hasn't been evaluated yet. Redundant anyway:
  with `UseShellExecute = $false` + `RedirectStandard* = $true` no console window appears in the
  first place.

**`Get-sqmSQLInstanceCheck`**
- New: check **Instance Collation** (status `Info`) - reports `server.Collation` on every run.
- New: check **Database Collation vs. Instance** (only with `-Detailed`) - lists all user
  databases whose collation differs from the instance collation as `Warning`.

**`Compare-sqmServerConfiguration`**
- New: **Collation (Instance)** is now always output in the report (`Category = "Collation"`),
  not only on a mismatch - important for migration checks.

## [1.8.2.0] — 2026-06-26

### ✨ Temporary sysadmin rights: AD login creation, cleanup & AlwaysOn

Extension of `Grant-sqmTemporarySysadmin` / `Invoke-sqmTempSysadminAction`:

- **Login is created if needed** — if the login is missing, the tool creates it via
  `CREATE LOGIN [DOMAIN\Account] FROM WINDOWS` (instead of aborting as before).
- **AD logins only** — `Grant-sqmTemporarySysadmin` rejects non-Windows logins; the existence
  check is restricted to `type IN ('U','G')` (no SQL/certificate logins).
- **PBM policy handling on creation** — if `DefaultPolicy` is configured, this policy is disabled
  via `Set-sqmSqlPolicyState -State Disable` before creation and re-enabled afterwards
  (controllable via `-DisablePolicy`, default `$true`).
- **A self-created login is removed after expiry** — new switch `-RemoveLogin` in
  `Invoke-sqmTempSysadminAction`: on revocation, `DROP LOGIN`, but as a safety net **only** if the
  login isn't attached to any other fixed server role (other than `public`). Logins that already
  existed before are always kept.
- **AlwaysOn-capable (default)** — if the instance is part of an AG, login creation, sysadmin
  grant, and revocation/cleanup are performed on **all replicas**. Each replica gets its own,
  locally running, self-deleting jobs → failover-robust. Can be disabled via `-PrimaryOnly`;
  individual replicas can be skipped via `-SkipSecondaryServers`.
- `Grant-sqmTemporarySysadmin` now returns **one result object per replica** (including
  `LoginExisted`); new event IDs 9003 (login created), 9004 (drop skipped), 9005 (login removed).

## [1.8.1.0] — 2026-06-26

### ✨ Temporary sysadmin rights with automatic revocation

For patching/installation situations: temporarily make a login **sysadmin**, then automatically
revoke it via a **self-deleting SQL Agent job**.

- **`Grant-sqmTemporarySysadmin`** — grants sysadmin for `-Days` days. Without `-StartDate`
  **immediately** (inline) + a revoke job scheduled for today+X; with `-StartDate` a grant job on
  the start date and a revoke job on start date+X. Optional **`-TicketNumber`** (work order
  number) for the log. `ConfirmImpact='High'` + `-WhatIf`.
- **`Invoke-sqmTempSysadminAction`** — runs `ALTER SERVER ROLE [sysadmin] ADD|DROP MEMBER`, logs
  to the **module log file + Windows Event Log** (source `sqmSQLTool`, including the work order
  number) and **deletes the calling job on success** (`sp_delete_job`). On error the job is kept
  (as failed). Also usable for **manual early revocation**.
- One-time jobs (`sp_add_schedule @freq_type=1`); job steps call the module via
  `Import-Module sqmSQLTool` (module name, no hardcoded path). The revoke job runs under the SQL
  Agent service account.

## [1.8.0.0] — 2026-06-26

### ✨ Source-aware auto-update on import

The auto-update (`AutoUpdate=$true`) now detects a newer version and updates **automatically
from the last-used installation source** - for **all** sources (previously only UNC updated
automatically, PSGallery/GitHub only gave a hint):

- **Source is remembered**: after installation, `Install.ps1` saves the source type + path
  (`Set-sqmConfig -InstallSourceType/-InstallSourcePath`). PSGallery installs are detected at
  runtime via `Get-InstalledModule` (new private `Get-sqmInstallSource`).
- **"Last source, else fallback" logic**: `Test-sqmModuleUpdate` first checks the last source; if
  it's unknown/unreachable, the chain PSGallery→GitHub→UNC applies.
- **Automatic update per source**: `Update-sqmModule` is a dispatcher - PSGallery →
  `Install-Module -Force` (scope automatically AllUsers/CurrentUser), GitHub → download + unpack
  release ZIP (new `Update-sqmFromGitHub`), UNC/LocalDir → file copy with backup (shared
  `Copy-sqmModuleFiles`).
- **Throttle**: the on-import check runs at most every `UpdateCheckIntervalHours` (default 24)
  via a marker file - no network calls on every import. Can still be skipped via
  `SQMSQLTOOL_SKIP_AUTO_UPDATE=1`.
- Robust: an update error (e.g. AllUsers without admin rights) **never** aborts the import.
- New config keys: `InstallSourceType`, `InstallSourcePath`, `UpdateCheckIntervalHours`.

## [1.7.9.0] — 2026-06-26

### ✨ Get-sqmADGroupMembersRecursive — real display name

- For **user accounts**, the real AD attribute **`displayName`** is now resolved (via
  `Get-ADUser`), instead of only showing the CN/name from `Get-ADGroupMember` (which for many
  accounts matches the login). The `DisplayName` column now shows the person's name. Fallback
  chain: `displayName` → CN/Name → `sAMAccountName`.
- **Hardened the LDAP fallback path:** if the `displayName` attribute was missing, `InvokeGet`
  threw an exception and the member was lost. Now reads tolerantly with the same fallback chain.

## [1.7.8.1] — 2026-06-25

### 🔧 Installer — secure the dbatools dependency

- **`Install.ps1`** now ensures the mandatory **`dbatools`** dependency **in the same scope**
  before the import test runs. Previously the installer assumed dbatools was already present →
  on a **fresh server without dbatools** the import test failed. With `-Scope AllUsers`,
  dbatools is installed system-wide (no more scope mismatch where an AllUsers module can't find a
  dbatools that only lives in CurrentUser in other/admin sessions). If dbatools is missing, it is
  installed from the PSGallery (TLS 1.2 + NuGet provider are set along with it).

## [1.7.8.0] — 2026-06-25

### 🐛 Critical fix — TrustServerCertificate never took effect (module-wide)

- **`sqmSQLTool.psm1`**: the call
  `Set-DbatoolsConfig -FullName 'sql.connection.trustcert' -Value $true -Scope Session` used the
  parameter **`-Scope`, which `Set-DbatoolsConfig` (dbatools 2.8.x) doesn't have**. The resulting
  exception was silently swallowed by the surrounding `catch` (only Write-Verbose), so
  `sql.connection.trustcert` was **never set**. Consequence: against **SQL Server 2022 over
  TCP**, virtually **every** dbatools connection failed with "The certificate chain was issued by
  an authority that is not trusted". Fix: removed `-Scope Session` (the setting applies
  session-wide anyway).

### 🐛 Fixes — Get-sqmServerUtilization (verified live against SQL 2022)

- The file was saved without a UTF-8 BOM/CRLF → PS 5.1 misread box/special characters (parse
  error). Now BOM+CRLF.
- Invalid format interpolation `$($x:N0)` → `.ToString('N0')`.
- Fixed DMV queries: `COUNT(*) FILTER(...)` (PostgreSQL) → `SUM(CASE...)`; ring-buffer CPU via
  **XML** (`record.value(...)`) instead of `JSON_VALUE`; memory snapshot as a single result set
  (CROSS JOIN).
- Single-row DMV result: `$result[0].Column` grabbed the first *column* of a DataRow instead of
  the row (→ 0 values). Now `@($result)[0]` + `ISNULL(...)` in SQL against DBNull.

## [1.7.7.0] — 2026-06-25

### ✨ New / enhancement — Invoke-sqmTsmConfiguration

TSM configuration can now represent real environments where INCLUDE/EXCLUDE is offloaded to a
separate file (INCLEXCL, e.g. `ie_dsm.opt`):

- **`-UseInclExclFile`**: resolves the `INCLEXCL` option from `dsm.opt` and writes the managed
  block into the referenced include/exclude file instead of `dsm.opt`.
- **`-InclExclPath`**: specify the target file explicitly (created if needed).
- **`-ExcludePatterns`**: custom EXCLUDE patterns instead of the fixed three SQL types.
- **`-IncludeRule`** (`@{ Path=...; ManagementClass=... }`): a dedicated management class per
  path (e.g. 365 days for a `01Year` directory).
- **Loosened ManagementClass validation**: `ValidateSet` → `ValidatePattern '^MC_[A-Za-z0-9._]+$'`.
  Classes actually in use like `MC_B_2.2_15.15.NA_IMG` or `MC_B_NL_NL_365.365.NA` are no longer
  rejected. **Backward-compatible**: previously valid calls remain valid.
- Result object extended with **`TargetFile`** (the file actually written).

### 🔧 Note

If a `dsm.opt`/ie file is under the control of a vendor TSM configurator, that tool may overwrite
the managed block - re-run if needed.

## [1.7.6.0] — 2026-06-25

### ✨ New

- **Get-sqmServerUtilization**: new reporting function for CPU/RAM utilization trends. Collects
  data from SQL Server DMVs across multiple points in time (default 6 snapshots of 10 seconds =
  1 minute): CPU %, memory usage, worker threads, compilations. Computes Min/Max/Avg per metric
  and generates reports (TXT/CSV/HTML). Parameters: `-SampleCount` (default 6),
  `-SampleIntervalSeconds` (default 10).

## [1.7.2.0] — 2026-06-22

### 🔧 Fixes

- **Show-sqmToolGui**: for ShouldProcess-capable commands, the "WhatIf (simulation)" checkbox
  was **pre-checked** (`Checked = $true`/`$supportsWhatIf`). This caused "Run" on exactly these
  commands to run unintentionally as a pure simulation instead of executing for real. The
  checkbox is now **disabled by default** (opt-in): "Run" executes for real, simulation must be
  checked deliberately.

## [1.7.1.0] — 2026-06-22

### ✨ New

- **Get-sqmDiskSpaceReport — bootstrap from backup history (method B2)**: new switch
  `-SeedFromBackupHistory`. As long as the snapshot history (B1) for a volume still has fewer
  than `-MinDataPoints` points, a growth rate is instead derived from `msdb.dbo.backupset`: per
  database, the data growth trend from the full-backup sizes (linear regression, from 3 points),
  distributed across volumes proportionally to data-file size. Bridges B1's ~5-run ramp-up time.
  Flagged with `ForecastBasis='BackupHistory'`, confidence `Low` (report column `Boot`). Once B1
  has enough snapshots, B1 takes over again. Only applies when the switch is set; requires read
  access to `msdb.dbo.backupset`.

## [1.7.0.0] — 2026-06-22

### ✨ New

- **Get-sqmDiskSpaceReport — growth forecast rebuilt on snapshot history (method B1)**: the
  forecast previously relied exclusively on AutoGrow events from the default trace and stayed
  empty whenever there were no automatic file-growth events in the time window (well-sized DBs)
  or the short default-trace retention had already evicted the events. Instead, on every run the
  volume usage is now written to a JSON history (`History\DiskHistory_<Instance>.json`) and
  evaluated over the last `-HistoryDays` days via **linear regression (least squares)**: `GB/day`,
  `DaysUntilFull`, and a confidence level (R²/point count: Low/Medium/High).
  - Measures the **actual consumption trend** (including data growth in pre-sized files) and is
    **mount-point-safe** (evaluated per `volume_mount_point`).
  - Before `-MinDataPoints` runs (default 5), the volume is transparently reported as "forecast
    still collecting data (n of m)" instead of silently `n/a`.
  - New parameters: `-HistoryPath`, `-MinDataPoints`, `-NoHistory`. New output fields:
    `DataPoints`, `ForecastConfidence`, `ForecastBasis`. Report columns: `GB/day`, `DaysFull`,
    `Conf`.
  - `-WhatIf` does not persist the history.
  - Note: for reliable forecasts, schedule the function regularly (e.g. a daily agent job).

## [1.6.4.0] — 2026-06-22

### 🔧 Fixes — invalid DMV columns (found via live run + static DMV validation against SQL 2022)

- **Get-sqmMissingIndexes**: the join referenced `mid.index_group_handle`, which doesn't exist in
  `sys.dm_db_missing_index_details` (only `index_handle`). The query returned "Invalid column
  name index_group_handle" → no results. Join fixed to
  `mid.index_handle = mig.index_handle`.
- **Get-sqmOperationStatus**: the AutoSeed query used the non-existent columns
  `total_size_bytes`, `start_time` and `estimated_completion_time_ms` from
  `sys.dm_hadr_physical_seeding_stats`. Corrected to the real columns `database_size_bytes`,
  `start_time_utc` and `estimate_time_complete_utc` (remaining time via `DATEDIFF` in ms), mapped
  by alias to the expected names.
- **Get-sqmAlwaysOnFailoverHistory**: an optional SQL addition read `ars.role_start_time`, which
  doesn't exist in `sys.dm_hadr_availability_replica_states`. Replaced with the valid column
  `current_configuration_commit_start_time_utc` (a UTC approximation; the Event Log, EventID
  1480, remains authoritative). Added UTC comparison and NULL protection.

## [1.6.3.0] — 2026-06-22

### 🔧 Fixes — dbatools parameter/cmdlet drift (found via static audit against dbatools 2.8.1, validated against local SQL 2022)

Mechanical parameter fixes:
- **Invoke-sqmRestoreDatabase**: `Get-DbaDefaultPath -Type Backup` → `(Get-DbaDefaultPath …).Backup`
  (`-Type` doesn't exist; affected the `-BackupBeforeRestore` path).
- **Test-sqmBackupIntegrity**: `Restore-DbaDatabase -FileListOnly` → `Read-DbaBackupHeader -FileList`
  (Restore-DbaDatabase has no `-FileListOnly`; the verify path already correctly used
  `-VerifyOnly`).
- **New-sqmBackupMaintenanceJob / New-sqmOlaMaintenanceJobs / New-sqmOlaSysDbBackupJob /
  New-sqmOlaUsrDbBackupJob**: `Set-DbaAgentJob -OperatorToEmail` → `-EmailOperator`.
- **Invoke-sqmDeployScripts**: `Connect-DbaInstance -EnableException` → `-ErrorAction Stop`
  (Connect-DbaInstance has no `-EnableException`).

Redesigns (cmdlet doesn't exist at all):
- **Invoke-sqmUpdateStatistics**: used `Update-DbaDbStatistic` - this cmdlet doesn't exist, so the
  function had no effect. Reimplemented via `Invoke-DbaQuery` with a real `UPDATE STATISTICS`;
  target statistics are determined server-side from `sys.stats`/`sys.dm_db_stats_properties`, so
  `-OnlyModified`, `-Index`, `-Table`, `-Statistics` and `-SamplePercent` (FULLSCAN/SAMPLE) now
  take effect.
- **Invoke-sqmConfigRollback**: `Set-DbaService -StartMode` doesn't exist. dbatools'
  `Get-DbaService` returns CIM instances of the `SqlService` class; the StartMode is now set via
  their CIM method `SetStartMode(UInt32)` (Automatic=2, Manual=3, Disabled=4). Works under PS 5.1
  and 7.
- **Sync-sqmLoginsToAlwaysOn**: `Get-DbaAgentServiceAccount` doesn't exist. The agent service
  account now comes from `sys.dm_server_services` (locale-robust `LIKE '%Agent%'`) via the
  existing SQL connection.

## [1.6.2.0] — 2026-06-22

### 🔧 Fixes

- **Invoke-sqmRestoreDatabase**: several dbatools parameters didn't match the installed version
  and aborted the real run:
  - `Export-DbaUser -Force` → `-Force` doesn't exist; now uses `-FilePath` (full path) without
    `-Force`. (Fixes "A parameter cannot be found that matches parameter name 'Force'".)
  - `Restore-DbaDatabase -NewDatabaseName/-DatabaseFilePath/-LogFilePath` → these parameters
    don't exist. The (possibly new) target name now goes through `-DatabaseName`
    (`$finalDbName`); the physical file names/paths are handled by the already-built
    `-FileMapping`. Renaming + moving is thereby version-stable.
  - User-export filename: `$DatabaseName_` was interpreted as an (empty) variable, so the DB name
    was missing from the name; now `${DatabaseName}` and a correct timestamp format.
- **Invoke-sqmRestoreDatabase**: fixed duplicate result rows on early returns (WhatIf/error). The
  `return $results` in the `process` block are now plain `return`; the `end` block returns the
  list exactly once.

## [1.6.1.0] — 2026-06-22

### 🔧 Fixes

- **Invoke-sqmRestoreDatabase**: aborted with "A parameter cannot be found that matches parameter
  name 'Database'" when the target database already existed. Caused by
  `Get-DbaAvailabilityGroup -Database` (this parameter doesn't exist; the parameter-binding error
  is terminating and isn't caught by `-ErrorAction SilentlyContinue`). AG membership is now
  checked via `Get-DbaAgDatabase`, and the AG object is reloaded via the AG name.
- **Invoke-sqmLogging**: the caller's `-WhatIf` leaked via `$WhatIfPreference` into the internal
  `Out-File`/`New-Item` calls and produced "What if: Output to File" noise while no log was
  written at all. Both calls now run with `-WhatIf:$false` (logging is a side channel and must
  not be subject to ShouldProcess).

## [1.6.0.0] — 2026-06-21

### ✨ New

- **Invoke-sqmNtfsSetup**: sets NTFS permissions for the SQL service accounts on the
  Data/Log/TempDB/Backup directories. Determines service accounts (Get-DbaService) and
  directories (Get-DbaDefaultPath + sys.master_files) automatically, writes an ACL backup (SDDL
  per directory) beforehand, supports `-WhatIf`/`-EnableException`. Closes the call in
  SQLSetupTool\Modules\PostInstall.psm1 that previously had no target.
- **Show-sqmToolGui**: a small WinForms interface (Visual Studio Dark) with all exported
  functions grouped by category; generates parameter inputs automatically (including a
  credential picker for PSCredential and dropdowns for ValidateSet/Enum), command preview,
  run/copy/help.

### 🔧 Fixes / maintenance

- **category-map.ps1** regenerated (was encoding-corrupt and incomplete); now covers all
  exported functions.
- **CI**: GitHub Actions workflow (PSScriptAnalyzer, BOM check, import PS 5.1 + 7, Pester).
- **Tests**: a contract test that freezes the function API used by SQLSetupTool.

## [1.5.1.0] — 2026-06-10

Version bump past the (misnamed) tag v1.5.0, so the accumulated fixes 1.4.8 - 1.4.15 are
unambiguously the newest version on GitHub and get picked up by the update mechanism. Content
identical to 1.4.15.0 (see entries below); no new function code.

## [1.4.15.0] — 2026-06-10

### 🔧 Fixes

- **New-sqmAutoLoginSyncJob / New-sqmAutoLoginCompareJob**: `-Overwrite` failed with "A parameter
  cannot be found that matches parameter name 'Force'". `Remove-DbaAgentJob -Force` doesn't exist
  in every dbatools version; now uses `-Confirm:$false` (version-stable, as in all other job
  functions).

## [1.4.14.0] — 2026-06-10

### 🔧 Fixes

- **New-sqmAutoLoginCompareJob**: the same schedule errors as before with the sync job
  ("SqlInstance is specified more than once", `ActiveStartTimeOfDay`, version-dependent
  `New-DbaAgentSchedule` parameters, duplicate schedules). The schedule is now created via native
  msdb procedures (`sp_add_schedule` / `sp_attach_schedule`); duplicates removed beforehand by
  `schedule_id`.

### ♻️ Simplification

- **New-sqmAutoLoginCompareJob**: the job step is now two lines - `Import-Module` plus
  `Compare-sqmAlwaysOnLogins -FailOnDrift`. No hashtable, no paths, no server name.
- **Compare-sqmAlwaysOnLogins**: new switch `-FailOnDrift`. On login drift (Warning/Critical),
  Windows Event 9001 (Splunk) is written and an exception is thrown, so the SQL Agent job turns
  red (drift alarm via the OnFailure operator). Implies `-NoOpen`; the report is written
  beforehand.

### 🌐 Other

- **Default output language switched to `en-US`** (module config `Language` + Get-sqmString
  fallback). Affects all strings localized via Get-sqmString. Note: reports that are still
  hardcoded German remain German until the multi-language migration is complete.

## [1.4.13.0] — 2026-06-10

### ♻️ Simplification

- **Sync-sqmLoginsToAlwaysOn** now runs sensibly with no arguments at all: `Force`,
  `BackupLogins` (each $true) and `BackupRetentionDays` (7) are defaults. A bare
  `Sync-sqmLoginsToAlwaysOn` keeps the secondaries fully in sync (SqlInstance = computer name, AG
  = the first one found, paths from the settings). Opt out via `-Force:$false` /
  `-BackupLogins:$false`.
- **New-sqmAutoLoginSyncJob**: the job step is now just two lines - `Import-Module` plus the
  parameterless call `Sync-sqmLoginsToAlwaysOn`. No hashtable, no paths, no server name, no AG in
  the step.

### 🔧 Fixes

- **New-sqmAutoLoginSyncJob**: "There are two or more schedules named …" - multiple schedules
  with the same name (from earlier failed attempts) are now removed by `schedule_id` in a loop
  before creating a new one, instead of via an ambiguous `@schedule_name`.
- **Sync-sqmLoginsToAlwaysOn**: reports failures via the Windows Event Log (source 'sqmSQLTool',
  EventId 9002) for Splunk - the lean job step no longer needs its own throw for that.

## [1.4.12.0] — 2026-06-10

### 🔧 Fixes

- **New-sqmAutoLoginSyncJob**: schedule creation failed in a version-dependent way on
  `New-DbaAgentSchedule` ("A parameter cannot be found that matches parameter name 'Force'", "…
  'sch_…' is not a valid value for the Schedule variable"). This cmdlet's parameters vary by
  dbatools version. The schedule is now created via native msdb procedures (`sp_add_schedule` /
  `sp_attach_schedule`) through `Invoke-DbaQuery` - equally stable across every SQL Server and
  dbatools version, no more API guessing.

## [1.4.11.0] — 2026-06-10

### 🔧 Fixes

- **New-sqmAutoLoginSyncJob**: job creation failed with "A parameter cannot be found that
  matches parameter name 'ActiveStartTimeOfDay'". `ActiveStartTimeOfDay` is an SMO property, not
  a `New-DbaAgentSchedule` parameter. The schedule now correctly uses `-StartTime` (format
  `HHMMSS`), `-FrequencyRecurrenceFactor` for Weekly/Monthly, and
  `-FrequencySubdayType Hours` / `-FrequencySubdayInterval` for hourly.

## [1.4.10.0] — 2026-06-10

### 🔧 Fixes

- **Copy-sqmLogins / AlwaysOn login sync**: a renamed `sa` wasn't recognized. Caused by an
  ordering bug - the dynamic sysadmin detection ran before `$srcConnParams` was defined, failed
  silently, and fell back to the literal `'sa'`. This allowed an `sa` renamed on one node to end
  up in the copy batch (SID collision 0x01 on the target).
  - ConnParams/credentials are now built BEFORE the detection.
  - `sa` is now additionally identified via the well-known SID `0x01` (name-independent) and is
    fundamentally never copied - not even with `-IncludeSystemLogins`.
  - The sysadmin query in Copy-sqmLogins and Sync-sqmLoginsToAlwaysOn was extended with
    `OR sid = 0x01`.

## [1.4.9.0] — 2026-06-10

### 🔧 Fixes

- **Get-sqmBlockingReport**: `most_recent_sql_handle` correctly read from
  `sys.dm_exec_connections` instead of `sys.dm_exec_sessions` (error "Invalid column name
  'most_recent_sql_handle'").
- **New-sqmAutoLoginSyncJob**: `SqlInstance` was bound twice when creating the schedule (error
  "parameter 'SqlInstance' is specified more than once") - now only explicitly once.

### ♻️ Refactoring

- **New-sqmAutoLoginSyncJob**: the job step was drastically simplified. Instead of ~60 lines of
  baked-in orchestration, now a lean direct call to `Sync-sqmLoginsToAlwaysOn`; on error `throw`
  → SQL Agent marks the job as failed (operator notification). No more hardcoded paths in the
  step.
- **Sync-sqmLoginsToAlwaysOn**: now handles retention (`-BackupRetentionDays`) and the AD orphan
  audit (`-AuditAdOrphans`, detection-only, Event Log 9003). `-BackupPath` uses the configured
  output path (`Get-sqmDefaultOutputPath`) instead of a fixed literal - all paths come from the
  settings.

## [1.4.8.0] — 2026-06-10

### ✨ New features

#### Remove-sqmAdOrphanLogin
Manual, safe removal of Windows logins whose AD account no longer exists ("dead" AD logins).
Deliberately manual only, not for unattended operation.
- ActiveDirectory module required (default `-AdModuleAction Abort`); no deletion without AD
- System logins and all sysadmin logins are always excluded; DB-owner logins are skipped
- Only treated as orphaned on a positive AD "not present" result; AD query errors → skip
- A rollback script (CREATE LOGIN FROM WINDOWS + server roles) is generated before the drop
- `ConfirmImpact = High`: `-WhatIf` / `-Confirm` apply

#### New-sqmAutoLoginSyncJob — new options
- `-Force` and `-BackupLogins` active by default: the running job keeps the secondaries fully in
  sync (password/language/default-DB drift), with a rollback backup. Opt out via `-Force:$false`
  / `-BackupLogins:$false`
- `-BackupRetentionDays` (default 7): cleans up backups, sync logs and audit reports
- `-AuditAdOrphans`: reports orphaned Windows logins after every run (sync log + Event Log
  EventId 9003 for Splunk) - detection only, no auto-delete

### 🔧 Fixes

- **Login backup query**: `password_hash` read from `sys.sql_logins` instead of
  `sys.server_principals` (error "Invalid column name 'password_hash'" with `-BackupLogins`)
- **Sync-sqmLoginsToAlwaysOn**: AG lookup now sorts by `name` instead of the non-existent column
  `creation_date`
- **Install.cmd / Update.cmd**: under GPO `RemoteSigned`, always stage locally first (removing
  Mark-of-the-Web), so execution from a UNC or RDP-redirected drive path is not blocked

## [1.4.0.0] — 2026-05-31

### ✨ New features

#### Get-sqmServerHardwareReport
Comprehensive HTML hardware report for local and remote systems:
- **RAM information**: total, available, DIMM details (manufacturer, size)
- **CPU details**: model, socket, core count, clock speed
- **Drives**: physical drives with logical partitions and utilization bars
- **VM detection**: Hyper-V, VMware, VirtualBox, KVM
- **System info**: network, operating system, SQL Server instances
- **Remote support**: CIM/WMI-based, opens the report automatically in the browser

### 🔧 Improvements

#### IntelliSense fix (PowerShell ISE / VS Code)
- `FunctionsToExport` in `sqmSQLTool.psd1` switched from the wildcard pattern `*-sqm*` to an
  explicit list of all 103 functions
- All functions now show up immediately in the IDE after `Import-Module sqmSQLTool`
- Faster IntelliSense performance

#### Code signing setup
- SignPath.io integration prepared (self-signed certificate + workflow)
- Application submitted for the SignPath.org Community plan

#### 4 new Reveal.js presentations
Interactive presentations at www.powershelldba.de/Praesentation/:
- **Performance & Diagnostics** (13 slides)
- **Security & Compliance** (12 slides)
- **Database Health & Best Practices** (12 slides)
- **Integration & External Systems** (12 slides)

---

## [1.3.0.0] — 2026-04-30

(Earlier versions not documented)
