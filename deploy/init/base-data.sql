-- Copy of InfraOrgITDocker/init/mysql/2-BaseData.sql: generic data for a fresh
-- deploy stack. Source of truth: the Docker repository.

USE `infraorgit`;


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!50503 SET NAMES utf8mb4 */;
/*!40103 SET @OLD_TIME_ZONE=@@TIME_ZONE */;
/*!40103 SET TIME_ZONE='+00:00' */;
/*!40014 SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0 */;
/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0 */;
/*!40101 SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='NO_AUTO_VALUE_ON_ZERO' */;
/*!40111 SET @OLD_SQL_NOTES=@@SQL_NOTES, SQL_NOTES=0 */;

LOCK TABLES `ApplicationTypes` WRITE;
/*!40000 ALTER TABLE `ApplicationTypes` DISABLE KEYS */;
REPLACE INTO `ApplicationTypes` (`Id`, `CreatedAt`, `Label`, `Name`, `SortOrder`, `UpdatedAt`, `Version`) VALUES (1,'2026-10-25 00:00:00.000000','Backend','Backend',10,'2026-10-25 00:00:00.000000',0),(2,'2026-10-25 00:00:00.000000','Frontend','Frontend',20,'2026-10-25 00:00:00.000000',0),(3,'2026-10-25 00:00:00.000000','SFTP','Sftp',30,'2026-10-25 00:00:00.000000',0),(4,'2026-10-25 00:00:00.000000','RabbitMQ','RabbitMq',40,'2026-10-25 00:00:00.000000',0),(5,'2026-10-25 00:00:00.000000','NGINX','Nginx',50,'2026-10-25 00:00:00.000000',0),(6,'2026-10-25 00:00:00.000000','HAProxy','HAProxy',60,'2026-10-25 00:00:00.000000',0),(7,'2026-10-25 00:00:00.000000','Elastic','Elastic',70,'2026-10-25 00:00:00.000000',0),(8,'2026-10-25 00:00:00.000000','Kibana','Kibana',80,'2026-10-25 00:00:00.000000',0),(9,'2026-10-25 00:00:00.000000','Kafka','Kafka',90,'2026-10-25 00:00:00.000000',0),(10,'2026-10-25 00:00:00.000000','MySQL/MariaDB','MySql',100,'2026-10-25 00:00:00.000000',0),(11,'2026-10-25 00:00:00.000000','MongoDB','MongoDb',110,'2026-10-25 00:00:00.000000',0),(12,'2026-10-25 00:00:00.000000','Redis','Redis',120,'2026-10-25 00:00:00.000000',0),(13,'2026-10-25 00:00:00.000000','PostgreSQL','PostgreSql',130,'2026-10-25 00:00:00.000000',0),(14,'2026-10-25 00:00:00.000000','SQL Server','SqlServer',140,'2026-10-25 00:00:00.000000',0),(15,'2026-10-25 00:00:00.000000','Oracle','Oracle',150,'2026-10-25 00:00:00.000000',0);
/*!40000 ALTER TABLE `ApplicationTypes` ENABLE KEYS */;
UNLOCK TABLES;

LOCK TABLES `EnvironmentDefinitions` WRITE;
/*!40000 ALTER TABLE `EnvironmentDefinitions` DISABLE KEYS */;
REPLACE INTO `EnvironmentDefinitions` (`Id`, `Name`, `Description`, `CreatedAt`, `UpdatedAt`, `Version`) VALUES (1,'PRE','Ambiente di pre-produzione','2026-10-28 14:00:19.887688','2026-10-28 14:00:19.887688',0),(2,'INT','Ambiente di test integrato','2026-10-28 14:00:19.890095','2026-10-28 14:00:19.890095',0),(3,'PROD','Ambiente di produzione','2026-10-28 14:00:19.891223','2026-10-28 14:00:19.891223',0);
/*!40000 ALTER TABLE `EnvironmentDefinitions` ENABLE KEYS */;
UNLOCK TABLES;

LOCK TABLES `Roles` WRITE;
/*!40000 ALTER TABLE `Roles` DISABLE KEYS */;
REPLACE INTO `Roles` (`Id`, `Name`, `Label`, `ScopeEnum`, `CreatedAt`, `UpdatedAt`, `Version`) VALUES (1,'ServerAdmin','Amministratore server','Environment','2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(2,'ServerOperator','Operatore server','Environment','2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(3,'SystemAdmin','Amministratore di sistema','System','2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0);
/*!40000 ALTER TABLE `Roles` ENABLE KEYS */;
UNLOCK TABLES;

LOCK TABLES `ConnectionPolicies` WRITE;
/*!40000 ALTER TABLE `ConnectionPolicies` DISABLE KEYS */;
REPLACE INTO `ConnectionPolicies` (`Id`, `Mode`, `UpdatedBy`, `CreatedAt`, `UpdatedAt`, `Version`) VALUES (1,'Auto','','2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0);
/*!40000 ALTER TABLE `ConnectionPolicies` ENABLE KEYS */;
UNLOCK TABLES;

LOCK TABLES `ServerUpdatePolicies` WRITE;
/*!40000 ALTER TABLE `ServerUpdatePolicies` DISABLE KEYS */;
REPLACE INTO `ServerUpdatePolicies` (`Id`, `CreatedAt`, `Enabled`, `LtsOnly`, `UpdatedAt`, `UpdatedBy`, `Version`) VALUES (1,'2026-10-25 00:00:00.000000',1,1,'2026-10-25 00:00:00.000000','',0);
/*!40000 ALTER TABLE `ServerUpdatePolicies` ENABLE KEYS */;
UNLOCK TABLES;

LOCK TABLES `Menus` WRITE;
/*!40000 ALTER TABLE `Menus` DISABLE KEYS */;
REPLACE INTO `Menus` (`Id`, `Name`, `Path`, `IsActive`, `HideBackButton`, `IsVisible`, `Order`, `ParentId`, `CreatedAt`, `UpdatedAt`, `Version`) VALUES (1,'Home','/',1,1,1,0,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(2,'Ambienti','/environments',1,1,1,1,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(3,'Applicazioni','/applications',1,1,1,1,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(4,'Providers','/providers',1,1,1,1,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(5,'Servers','/servers',1,1,1,1,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(6,'Ambiente {name}','/environments/{id}',1,0,0,0,2,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(7,'Applicazione {name}','/applications/{id}',1,0,0,0,3,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(8,'Server {name}','/servers/{id}',1,0,0,0,5,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(9,'Provider {name}','/providers/{id}',1,0,0,0,4,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(10,'Diagrammi','/diagrams',1,1,1,10,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(12,'Progetti','/projects',1,1,1,30,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(13,'Users','/users',1,1,1,40,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(14,'Groups','/groups',1,1,1,50,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(15,'Roles','/roles',1,1,1,60,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(16,'Menu','/menu',1,1,1,70,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(18,'Progetto {name}','/projects/{id}',1,0,0,0,12,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(19,'Credenziali','/credentials',1,1,1,80,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(20,'Comandi','/commands',1,1,1,81,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(21,'Test di rete','/reachability',1,1,1,82,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(22,'Registro esecuzioni','/executions',1,1,1,83,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(23,'Registro audit','/audit',1,1,1,84,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(24,'Tunnel attivi','/tunnels',1,1,1,85,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(25,'Agenti MCP','/approvals',1,1,1,86,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(26,'Impostazioni','/settings',1,1,1,90,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(27,'HAProxy','/haproxy',1,1,1,6,NULL,'2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0),(28,'Certificati','/certificates',1,1,1,7,NULL,'2026-11-30 00:00:00.000000','2026-11-30 00:00:00.000000',0),(29,'Token API','/tokens',1,1,1,95,NULL,'2026-12-03 00:00:00.000000','2026-12-03 00:00:00.000000',0);
/*!40000 ALTER TABLE `Menus` ENABLE KEYS */;
UNLOCK TABLES;

LOCK TABLES `MenuRole` WRITE;
/*!40000 ALTER TABLE `MenuRole` DISABLE KEYS */;
REPLACE INTO `MenuRole` (`MenuId`, `RolesId`) VALUES (13,3),(14,3),(15,3),(16,3),(19,3),(20,3),(21,3),(22,3),(23,3),(26,3);
/*!40000 ALTER TABLE `MenuRole` ENABLE KEYS */;
UNLOCK TABLES;

LOCK TABLES `Users` WRITE;
/*!40000 ALTER TABLE `Users` DISABLE KEYS */;
REPLACE INTO `Users` (`Id`, `Name`, `Surname`, `Username`, `CreatedAt`, `UpdatedAt`, `Version`) VALUES (-1,'Dev','Admin','admin','2026-10-25 00:00:00.000000','2026-10-25 00:00:00.000000',0);
/*!40000 ALTER TABLE `Users` ENABLE KEYS */;
UNLOCK TABLES;

LOCK TABLES `RoleUser` WRITE;
/*!40000 ALTER TABLE `RoleUser` DISABLE KEYS */;
REPLACE INTO `RoleUser` (`RolesId`, `UsersId`) VALUES (3,-1);
/*!40000 ALTER TABLE `RoleUser` ENABLE KEYS */;
UNLOCK TABLES;

LOCK TABLES `Translations` WRITE;
/*!40000 ALTER TABLE `Translations` DISABLE KEYS */;
REPLACE INTO `Translations` (`Id`, `EntityType`, `EntityId`, `Field`, `Language`, `Value`, `CreatedAt`, `UpdatedAt`, `Version`) VALUES (1,'Menu',1,'Name','en','Home','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(2,'Menu',2,'Name','en','Environments','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(3,'Menu',3,'Name','en','Applications','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(4,'Menu',4,'Name','en','Providers','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(5,'Menu',5,'Name','en','Servers','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(6,'Menu',6,'Name','en','Environment {name}','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(7,'Menu',7,'Name','en','Application {name}','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(8,'Menu',8,'Name','en','Server {name}','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(9,'Menu',9,'Name','en','Provider {name}','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(10,'Menu',10,'Name','en','Diagrams','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(11,'Menu',12,'Name','en','Projects','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(12,'Menu',13,'Name','en','Users','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(13,'Menu',14,'Name','en','Groups','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(14,'Menu',15,'Name','en','Roles','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(15,'Menu',16,'Name','en','Menu','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(16,'Menu',18,'Name','en','Project {name}','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(17,'Menu',19,'Name','en','Credentials','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(18,'Menu',20,'Name','en','Commands','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(19,'Menu',21,'Name','en','Network tests','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(20,'Menu',22,'Name','en','Execution log','2026-10-29 10:59:55.610516','2026-10-29 10:59:55.610516',0),(32,'Role',1,'Label','en','Server administrator','2026-10-29 10:59:55.614861','2026-10-29 10:59:55.614861',0),(33,'Role',2,'Label','en','Server operator','2026-10-29 10:59:55.614861','2026-10-29 10:59:55.614861',0),(34,'Role',3,'Label','en','System administrator','2026-10-29 10:59:55.614861','2026-10-29 10:59:55.614861',0);
REPLACE INTO `Translations` (`Id`, `EntityType`, `EntityId`, `Field`, `Language`, `Value`, `CreatedAt`, `UpdatedAt`, `Version`) VALUES (35,'Menu',25,'Name','en','MCP agents','2026-11-15 00:00:00.000000','2026-11-15 00:00:00.000000',0);
REPLACE INTO `Translations` (`Id`, `EntityType`, `EntityId`, `Field`, `Language`, `Value`, `CreatedAt`, `UpdatedAt`, `Version`) VALUES (36,'Menu',13,'Name','it','Utenti','2026-12-01 00:00:00.000000','2026-12-01 00:00:00.000000',0),(37,'Menu',14,'Name','it','Gruppi','2026-12-01 00:00:00.000000','2026-12-01 00:00:00.000000',0),(38,'Menu',15,'Name','it','Ruoli','2026-12-01 00:00:00.000000','2026-12-01 00:00:00.000000',0);
/*!40000 ALTER TABLE `Translations` ENABLE KEYS */;
UNLOCK TABLES;
/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;

/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;
/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;
/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;
/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
/*!40111 SET SQL_NOTES=@OLD_SQL_NOTES */;

