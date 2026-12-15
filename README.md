# Дипломная работа по профессии «Системный администратор»

**Студент:** Шаблевский Олег Николаевич
**Проект:** Отказоустойчивая инфраструктура сайта в Yandex Cloud
**Дата:** декабрь 2026

## Содержание
- [Задача](#Задача)
- [Инфраструктура](#Инфраструктура)
  - [Сайт](#Сайт)
  - [Мониторинг](#Мониторинг)
  - [Логи](#Логи)
  - [Сеть](#Сеть)
  - [Резервное копирование](#Резервное-копирование)
- [Выполнение работы](#Выполнение-работы)

## Задача

Разработать отказоустойчивую инфраструктуру для сайта с мониторингом, сбором логов и резервным копированием. Инфраструктура развёрнута в Yandex Cloud средствами Terraform и Ansible.


## Инфраструктура

### Виртуальные машины

| ВМ            | Зона          | Внутр. IP     | Публ. IP        | vCPU | RAM   | Диск  | Назначение                       |
|---------------|---------------|---------------|-----------------|------|-------|-------|----------------------------------|
| nginx-web-1   | ru-central1-a | 192.168.10.3  | —               | 2    | 2 ГБ  | 10 ГБ | веб-сервер (приватная подсеть)   |
| nginx-web-2   | ru-central1-e | 192.168.20.3  | —               | 2    | 2 ГБ  | 10 ГБ | веб-сервер (приватная подсеть)   |
| elasticsearch | ru-central1-a | 192.168.10.4  | —               | 2    | 4 ГБ  | 30 ГБ | хранение логов (приватная)       |
| zabbix        | ru-central1-d | 192.168.30.4  | 84.201.149.51   | 2    | 2 ГБ  | 10 ГБ | мониторинг (публичная)           |
| kibana        | ru-central1-d | 192.168.30.5  | 153.51.170.35   | 2    | 2 ГБ  | 10 ГБ | визуализация логов (публичная)   |
| bastion       | ru-central1-d | 192.168.30.3  | 153.51.173.173  | 2    | 2 ГБ  | 10 ГБ | jump host, открыт только порт 22 |

Версии ПО: nginx 1.22.1, Elasticsearch/Kibana/Filebeat 7.17.9, Zabbix 6.x

Все ВМ созданы в трёх зонах доступности (a, d, e) — веб-серверы разнесены по зонам как основа отказоустойчивости под балансировщиком. Конфигурации минимальные (2 vCPU 20% Intel Ice Lake, 10 ГБ дисков), только для Elasticsearch увеличены память (4 ГБ) и диск (30 ГБ) под индексы логов.

![alt text](img/05.png)
![alt text](img/06.png)
![alt text](img/07.png)
![alt text](img/08.png)
![alt text](img/09.png)
![alt text](img/10.png)
![alt text](img/11.png)
![alt text](img/12.png)
![alt text](img/13.png)
![alt text](img/14.png)
![alt text](img/15.png)
![alt text](img/16.png)


### Сайт

- Две ВМ nginx-web-1 и nginx-web-2 в разных зонах (ru-central1-a и ru-central1-e), идентичные ОС и содержимое, статичный сайт.
- ВМ без внешних IP, доступ по SSH — только через bastion.
- Установлен nginx 1.22.1, обе ноды отвечают на порт 80.

Балансировщик (Yandex Application Load Balancer) собран по шагам из задания:

1. Target group с двумя веб-ВМ;
2. Backend group с healthcheck на корень `/`, порт 80, протокол HTTP;
3. HTTP router: путь `/` → созданная backend group;
4. Application Load Balancer с HTTP router, listener типа auto, порт 80.

Проверка:

```bash
curl -v http://51.250.80.133:80
```

Обе ноды получают трафик; при остановке одной — сайт продолжает отвечать (проверено принудительной остановкой nginx-web-2).


![alt text](img/05-1.png)
![alt text](img/05-2.png)


### Мониторинг

- ВМ zabbix (публичная подсеть, 80/TCP открыт для веб-интерфейса Zabbix), развёрнут Zabbix-сервер и веб-интерфейс.
- Zabbix Agent 2 установлен на все пять серверов (nginx-web-1, nginx-web-2, elasticsearch, kibana, bastion), агенты отправляют метрики на сервер. Агент на сам Zabbix Server не устанавливался — метрики сервера доступны во встроенном хосте Zabbix server.
- Настроены дашборды по принципу USE (Utilization, Saturation, Errors) для CPU, RAM, дисков, сети и HTTP-запросов к веб-серверам.
- На графиках заданы thresholds (пороговые линии) по ключевым метрикам: загрузка CPU, использование памяти, заполненность дисков.

Проверка: все пять хостов в Zabbix имеют статус «Available» (зелёные), последние данные по метрикам свежие.

![alt text](img/22.png)
![alt text](img/29.png)
![alt text](img/30.png)
![alt text](img/23.png)
![alt text](img/24.png)
![alt text](img/25.png)
![alt text](img/26.png)
![alt text](img/27.png)
![alt text](img/28.png)
![alt text](img/31.png)
![alt text](img/32.png)
![alt text](img/33.png)



### Логи

- ВМ elasticsearch (приватная подсеть, 4 ГБ RAM, диск 30 ГБ) — Elasticsearch 7.17.9, кластер shablevsky-diplom (single-node), статус green. Для всех индексов задано number_of_replicas: 0 — на одной ноде реплики разместить невозможно, это сознательное решение. Активных шардов — 16.
- На веб-серверах установлен Filebeat, настроена отправка access.log и error.log nginx в Elasticsearch.
- ВМ kibana (публичная подсеть) — Kibana подключена к Elasticsearch.

Проверки:

```bash
# состояние кластера
curl http://192.168.10.4:9200/_cluster/health?pretty
# ответ: status "green", active_shards 16, unassigned_shards 0, active_shards_percent 100.0

# доступность Kibana
curl -I http://153.51.170.35:5601
# ответ: HTTP/1.1 302 Found, location: /spaces/enter — редирект на веб-интерфейс

```

Индексы filebeat создаются, логи nginx видны в Kibana (discover по индексу filebeat-*).


![alt text](img/17.png)
![alt text](img/18.png)
![alt text](img/19.png)
![alt text](img/20.png)
![alt text](img/21.png)
![alt text](img/34.png)
![alt text](img/35.png)
![alt text](img/36.png)
![alt text](img/37.png)
![alt text](img/38.png)
![alt text](img/40.png)
![alt text](img/41.png)
![alt text](img/42.png)

### Сеть

- Один VPC, три подсети: приватные 192.168.10.0/24 (зона a) и 192.168.20.0/24 (зона e), публичная 192.168.30.0/24 (зона d).
- В приватных подсетях: nginx-web-1, nginx-web-2, elasticsearch. В публичной: zabbix, kibana, bastion и балансировщик.
- **Bastion host** — единственная ВМ для SSH-доступа в приватный контур, открыт только порт 22. Подключение к приватным ВМ через ProxyCommand:

```
ssh -J shablevsky@153.51.173.173 shablevsky@192.168.10.3
```

- Ansible подключается к приватным ВМ через bastion (ProxyCommand в ssh-конфигурации), inventory использует FQDN-имена вида `<name>.ru-central1.internal`, а не IP-адреса.
- **NAT-шлюз** — исходящий доступ в интернет для ВМ внутреннего контура (установка пакетов, обновления) без назначения им публичных адресов.
- **Security groups** ограничивают входящий трафик только необходимыми портами:
  - bastion: только 22/TCP;
  - веб-ВМ: 80/TCP только от балансировщика, 22 только от bastion;
  - elasticsearch: 9200 только от веб-ВМ (filebeat) и kibana;
  - zabbix: 10051 от агентов, 80 для веб-интерфейса;
  - kibana: 5601 для доступа извне.

![alt text](img/45.png)

### Резервное копирование

- Для всех дисков всех ВМ создано расписание снимков `snapshot-diplom` — ежедневное копирование в 01:30 UTC.
- Срок жизни снимка ограничен неделей: **retention-period 168h** — снимки старше 7 дней удаляются автоматически.

Конфигурация расписания:

```yaml
name: snapshot-diplom
status: ACTIVE
schedule_policy:
  expression: 30 1 * * *
retention_period: 168h
```

Результат работы расписания подтверждён фактическими прогонами: по каждому диску (nginx-web-1, nginx-web-2, elasticsearch, kibana, zabbix, bastion) создаются ежедневные снимки со статусом READY.

![alt text](img/43.png)
![alt text](img/44.png)

## Выполнение работы

Порядок выполнения:

1. Terraform-конфигурация разворачивает VPC, подсети, NAT-шлюз, security groups, шесть ВМ и компоненты балансировщика (`terraform apply`).
2. Ansible (через bastion) накатывает nginx на веб-серверы, Elasticsearch, Kibana, Zabbix-сервер и агенты, filebeat.
3. Настраиваются USE-дашборды и thresholds в Zabbix.
4. Создаётся расписание снапшотов с retention 7 дней.
5. Проводятся проверки: curl на балансер, health-статус Elasticsearch, 302 (редирект) от Kibana, зелёные хосты в Zabbix, наличие снапшотов.

![alt text](img/02.png)
![alt text](img/03.png)
![alt text](img/04.png)
