# Data Dictionary — Gmail ETL

<details>
    <summary>Содержание</summary>

- [1. Общая информация](#1-общая-информация)
  - [1.1. Назначение документа](#11-назначение-документа)
  - [1.2. Область описания](#12-область-описания)
- [2. Концептуальная модель](#2-концептуальная-модель)
  - [2.1. Бизнес-сущности](#21-бизнес-сущности)
  - [2.2. Бизнес-связи](#22-бизнес-связи)
  - [2.3. ER-диаграмма](#23-er-диаграмма)
- [3. Логическая модель Data Vault 2.0](#3-логическая-модель-data-vault-20)
  - [3.1. Перечень объектов](#31-перечень-объектов)
  - [3.2. Правила формирования ключей](#32-правила-формирования-ключей)
- [4. Физическая модель](#4-физическая-модель)
  - [4.1. Исходные и подготовительные модели](#41-исходные-и-подготовительные-модели)
    - [`stg_raw.emails`](#stg_rawemails)
    - [`stg_raw.email_errors`](#stg_rawemail_errors)
    - [`stg_raw.receipts`](#stg_rawreceipts)
    - [`stg_raw.receipt_items`](#stg_rawreceipt_items)
    - [`stg_prepared.receipt_dedup`](#stg_preparedreceipt_dedup)
    - [`stg_prepared.store_dedup`](#stg_preparedstore_dedup)
    - [`stg_prepared.product_dedup`](#stg_preparedproduct_dedup)
  - [4.2. Модели Raw Vault](#42-модели-raw-vault)
    - [`stg_transformed.hub_store`](#stg_transformedhub_store)
    - [`stg_transformed.sat_store`](#stg_transformedsat_store)
    - [`stg_transformed.hub_receipt`](#stg_transformedhub_receipt)
    - [`stg_transformed.sat_receipt`](#stg_transformedsat_receipt)
    - [`stg_transformed.hub_product`](#stg_transformedhub_product)
    - [`stg_transformed.link_receipt_store`](#stg_transformedlink_receipt_store)
    - [`stg_transformed.link_receipt_product`](#stg_transformedlink_receipt_product)
    - [`stg_transformed.sat_receipt_product_line`](#stg_transformedsat_receipt_product_line)
- [5. Правила историзации](#5-правила-историзации)
- [6. Технические особенности загрузки](#6-технические-особенности-загрузки)

</details>

## 1. Общая информация

### 1.1. Назначение документа

Документ описывает структуру данных DWH: назначение таблиц и представлений, атрибуты, ключи, связи, правила подготовки данных и загрузки.

### 1.2. Область описания

| Слой | Назначение | Схема/формы | Статус реализации |
|---|---|---|---|
| Raw | Хранение исходных данных, полученных из Gmail | `stg_raw` | Реализован |
| Prepared | Дедупликация данных чеков, магазинов и товарных позиций | `stg_prepared` | Реализован |
| Core / Raw Vault | Интеграция бизнес-сущностей и хранение истории | `stg_transformed` | Реализован |
| Data Marts | Подготовка данных для аналитики | `marts` | В разработке |

## 2. Концептуальная модель

### 2.1. Бизнес-сущности

| Сущность | Описание | Основные атрибуты |
|---|---|---|
| Чек (`Receipt`) | Электронный документ о покупке | Номер чека, дата, сумма |
| Магазин (`Store`) | Торговая организация или точка продаж | ИНН, наименование точки, компания, адрес |
| Товар (`Product`) | Товар, приобретённый покупателем | Название товара |
| Позиция чека (`Receipt Item`) | Отдельная товарная позиция внутри чека | Количество ед., цена за ед., сумма |

### 2.2. Бизнес-связи

| Связь | Описание | Кардинальность |
|---|---|---|
| Receipt — Store | Чек оформлен в магазине | Многие чеки к одному магазину |
| Receipt — Product | Чек содержит товар | Многие ко многим через товарную позицию |
| Receipt — Receipt Item | Чек состоит из товарных позиций | Один ко многим |
| Product — Receipt Item | Товар представлен в товарной позиции | Один ко многим |

### 2.3. ER-диаграмма

![DWH-architecture](./img/dwh_data_vault.png)

## 3. Логическая модель Data Vault 2.0

### 3.1. Перечень объектов

| Таблица | Тип объекта | Бизнес-сущность / связь | Назначение |
|---|---|---|---|
| `hub_receipt` | Hub | Receipt | Идентификация чеков |
| `sat_receipt` | Satellite | Receipt | Атрибуты чека и история изменений |
| `hub_store` | Hub | Store | Идентификация магазинов |
| `sat_store` | Satellite | Store | Атрибуты магазина и история изменений |
| `hub_product` | Hub | Product | Идентификация товаров |
| `link_receipt_store` | Link | Receipt — Store | Связь чека с магазином |
| `link_receipt_product` | Link | Receipt — Product | Связь чека с товаром |
| `sat_receipt_product_line` | Satellite | Receipt — Product | Атрибуты товарной позиции |

Отдельный сателлит товара не используется: наименование товара хранится в атрибуте хаба `hub_product.name`.

### 3.2. Правила формирования ключей

| Объект | Бизнес-ключ | Hash key | Правило формирования |
|---|---|---|---|
| `hub_receipt` | `receipt_id` + `date_purchase` | `receipt_hash` | `md5(concat(receipt_id, date_purchase))::bytea` |
| `hub_store` | `rnn` | `store_hash` | `md5(rnn)::bytea` |
| `hub_product` | `name` | `product_hash` | `md5(product_name)::bytea` |
| `link_receipt_store` | Комбинация receipt + store | `receipt_store_hash` | `md5(concat(receipt_hash, store_hash))::bytea` |
| `link_receipt_product` | Комбинация receipt + product + цена | `receipt_product_hash` | `md5(concat(receipt_hash, product_hash, price_per_item))::bytea` |

Дополнительные правила:
- Алгоритм хеширования: PostgreSQL `MD5`, результат приводится к `bytea`.
- Составные текстовые значения передаются в `concat` без явного разделителя; исходные значения должны быть нормализованы на уровне подготовительных моделей.
- Для повторной загрузки hub-модели и линков применяются уникальные ключи.
- `load_date` задаётся вызовом `current_timestamp::timestamp` во время выполнения dbt-модели.

## 4. Физическая модель
  
### 4.1. Исходные и подготовительные модели

#### `stg_raw.emails`

Таблица исходных электронных писем.

| Поле | Тип данных | Обязательное | Ключ | Описание |
|---|---|---|---|---|
| `raw_id` | INTEGER | Да | PK | Автоматически генерируемый идентификатор строки |
| `message_id` | VARCHAR(16) | Да | UNIQUE | Идентификатор письма Gmail |
| `sender_email` | TEXT | Да | — | Адрес отправителя |
| `received_at` | TIMESTAMP | Да | — | Дата и время получения письма |
| `payload_data` | TEXT | Да | — | Содержимое письма в исходном формате |
| `loaded_at` | TIMESTAMP | Нет | — | Время загрузки строки, по умолчанию `now()` |
| `parse_status` | NUMERIC(1) | Нет | — | Статус обработки: 0 — новое, 1 — обработано, -1 — ошибка |
| `parsed_at` | TIMESTAMP | Нет | — | Время обработки письма |

#### `stg_raw.email_errors`

Таблица ошибок обработки электронных писем. Связь `message_id` — `stg_raw.emails.message_id`

| Поле | Тип данных | Обязательное | Ключ | Описание |
|---|---|---|---|---|
| `raw_id` | INTEGER | Да | PK | Автоматически генерируемый идентификатор строки |
| `message_id` | VARCHAR(16) | Да | FK | Идентификатор письма Gmail |
| `created_at` | TIMESTAMP | Нет | — | Время фиксации ошибки, по умолчанию `now()` |
| `traceback` | TEXT | Да | — | Текстовое описание ошибки |

#### `stg_raw.receipts`

Таблица распарсенных чеков, получаемая из письма и его JSON-полей.

| Поле | Тип данных | Обязательное | Ключ | Описание |
|---|---|---|---|---|
| `raw_id` | INTEGER | Да | PK | Автоматически генерируемый идентификатор строки |
| `message_id` | VARCHAR(16) | Да | UNIQUE | Идентификатор письма Gmail |
| `receipt_id` | VARCHAR(8) | Да | — | Номер чека |
| `date_purchase` | TIMESTAMP | Да | — | Дата покупки |
| `total_sum` | NUMERIC(8,2) | Да | — | Итоговая сумма чека |
| `store_json` | JSONB | Да | — | JSON с реквизитами магазина |
| `items_json` | JSONB | Да | — | JSON-массив товарных позиций |
| `loaded_at` | TIMESTAMP | Нет | — | Время загрузки строки, по умолчанию `now()` |

#### `stg_raw.receipt_items`

| Параметр | Значение |
|---|---|
| Слой | Raw |
| Тип объекта | Представление |
| Назначение | Разбор полей исходной таблицы чеков и массива товарных позиций |
| Гранулярность | Одна запись соответствует одной товарной позиции в составе электронного чека. Атрибуты чека и магазина повторяются для каждой товарной позиции. |
| Источник | `stg_raw.receipts` |

| Поле | Тип данных | Ключ | Описание | Источник | Поле источника | Правило преобразования |
|---|---|---|---|---|---|---|
| `raw_id` | INTEGER | — | Идентификатор исходной строки | `stg_raw.receipts` | `raw_id` | Прямое копирование |
| `message_id` | VARCHAR(16) | — | Идентификатор письма Gmail | `stg_raw.receipts` | `message_id` | Прямое копирование |
| `receipt_id` | VARCHAR(8) | BK | Номер чека | `stg_raw.receipts` | `receipt_id` | Прямое копирование |
| `date_purchase` | TIMESTAMP | BK | Дата покупки | `stg_raw.receipts` | `date_purchase` | Прямое копирование |
| `total` | NUMERIC(8,2) | — | Итоговая сумма чека | `stg_raw.receipts` | `total_sum` | Прямое копирование |
| `rnn` | TEXT | — | Идентификационный номер налогоплательщика (магазина) | `stg_raw.receipts` | `store_json` | Извлечение из массива |
| `store_name` | TEXT | — | Название магазина | `stg_raw.receipts` | `store_json` | Извлечение из массива |
| `address` | TEXT | — | Адрес магазина | `stg_raw.receipts` | `store_json` | Извлечение из массива |
| `company` | TEXT | — | Торговая компания | `stg_raw.receipts` | `store_json` | Извлечение из массива |
| `product_name` | TEXT | — | Наименование товара | `stg_raw.receipts` | `items_json` | Извлечение из массива |
| `unit` | TEXT | — | Единица измерения | `stg_raw.receipts` | `items_json` | Извлечение из массива |
| `quantity` | NUMERIC(10,3) | — | Количество товара | `stg_raw.receipts` | `items_json` | Извлечение из массива, CAST в NUMERIC |
| `amount_price` | NUMERIC(12,2) | — | Общая сумма товарной строки из источника | `stg_raw.receipts` | `items_json` | Извлечение из массива, CAST в NUMERIC |
| `price_per_item` | NUMERIC(12,2) | — | Цена единицы товара | `stg_raw.receipts` | `items_json` | 	Извлечение из массива, CAST в NUMERIC |
| `loaded_at` | TIMESTAMP | — | Время загрузки исходной строки | `stg_raw.receipts` | `loaded_at` | Прямое копирование |

#### `stg_prepared.receipt_dedup`

Представление с одной актуальной строкой на `receipt_hash`; выбирается запись с максимальным `loaded_at`.

| Поле | Тип данных | Назначение | Источник | Поле источника | Правило преобразования |
|---|---|---|---|---|---|
| `receipt_hash` | BYTEA | Хеш ключа чека | `receipt_items` | `receipt_id`, `date_purchase` | Хеширование MD5 |
| `receipt_id` | VARCHAR(8) | Номер чека | `receipt_items` | `receipt_id` | Прямое копирование |
| `date_purchase` | TIMESTAMP | Дата покупки | `receipt_items` | `date_purchase` | Прямое копирование |
| `total` | NUMERIC(8,2) | Итоговая сумма чека | `receipt_items` | `total` | Прямое копирование |
| `loaded_at` | TIMESTAMP | Время загрузки записи | `receipt_items` | `loaded_at` | Окно по `receipt_hash`, выбор `loaded_at desc` |

#### `stg_prepared.store_dedup`

Представление с одной актуальной строкой на `store_hash`; выбирается запись с максимальным `loaded_at`.

| Поле | Тип данных | Назначение | Источник | Поле источника | Правило преобразования |
|---|---|---|---|---|---|
| `store_hash` | BYTEA | Хеш ключа магазина | `receipt_items` | `rnn` | Хеширование MD5 |
| `rnn` | TEXT | Идентификационный номер налогоплательщика (магазина) | `receipt_items` | `rnn` | Прямое копирование |
| `name` | TEXT | Название магазина | `receipt_items` | `store_name` | Прямое копирование |
| `address` | TEXT | Адрес магазина | `receipt_items` | `address` | Прямое копирование |
| `company` | TEXT | Торговая компания | `receipt_items` | `company` | Прямое копирование |
| `loaded_at` | TIMESTAMP | Время загрузки записи | `receipt_items` | `loaded_at` | Окно по `store_hash`, выбор `loaded_at desc` |

#### `stg_prepared.product_dedup`

Представление товарных строк. Суммирование товаров в чеке, если каждый указан отдельной позицией.

| Поле | Тип данных | Назначение | Источник | Поле источника | Правило преобразования |
|---|---|---|---|---|---|
| `raw_id` | INTEGER | Связь с исходной записью чека | `receipt_items` | `raw_id` | Прямое копирование |
| `product_hash` | BYTEA | Хеш названия товара | `receipt_items` | `product_name` | Хеширование MD5 |
| `receipt_hash` | BYTEA | Хеш ключа чека | `receipt_items` | `receipt_id`, `date_purchase` | Хеширование MD5 |
| `name` | TEXT | Название товара | `receipt_items` | `product_name` | Прямое копирование |
| `unit` | TEXT | Единица измерения | `receipt_items` | `unit` | Прямое копирование |
| `quantity` | NUMERIC(10,3) | Количество товара | `receipt_items` | `quantity` | Суммирование повторяющихся позиций; иначе исходное значение |
| `total_price` | NUMERIC(12,2) | Сумма товарной строки | `receipt_items` | `amount_price` | Суммирование повторяющихся позиций; иначе исходное значение |
| `price_per_item` | NUMERIC(12,2) | Цена единицы товара | `receipt_items` | `price_per_item` | Прямое копирование |
| `loaded_at` | TIMESTAMP | Время загрузки записи | `receipt_items` | `loaded_at` | Окно по товару и цене, выбор `loaded_at desc` |

### 4.2. Модели Raw Vault

#### `stg_transformed.hub_store`

| Поле | Тип данных | Обязательное | Ключ | Описание | Источник | Поле источника | Правило преобразования |
|---|---|---|---|---|---|---|---|
| `store_hash` | BYTEA | Да | PK | Хеш ИНН магазина | `store_dedup` | `store_hash` | Прямое копирование |
| `rnn` | VARCHAR(12) | Да | BK | Идентификационный номер налогоплательщика (магазина) | `store_dedup` | `rnn` | Прямое копирование |
| `load_date` | TIMESTAMP | Да | — | Время загрузки | dbt runtime | — | `current_timestamp::timestamp` |
| `record_source` | TEXT | Да | — | Источник записи | dbt runtime | — | Ссылка на `store_dedup` |

#### `stg_transformed.sat_store`

PK-составной ключ: (`store_hash`, `load_date`). Связь `store_hash` — `hub_store.store_hash`.

| Поле | Тип данных | Обязательное | Ключ | Описание | Источник | Поле источника | Правило преобразования |
|---|---|---|---|---|---|---|---|
| `store_hash` | BYTEA | Да | FK/PK-компонент | Ссылка на хаб магазина | `store_dedup` | `store_hash` | Прямое копирование |
| `load_date` | TIMESTAMP | Да | PK-компонент | Время загрузки атрибутов | dbt runtime | — | `current_timestamp::timestamp` |
| `record_source` | TEXT | Да | — | Источник записи | dbt runtime | — | Ссылка на `store_dedup` |
| `hash_diff` | BYTEA | Да | — | MD5 от ИНН, названия, компании и адреса | `store_dedup` | `rnn`, `name`, `company`, `address` | Хеширование MD5 |
| `rnn` | VARCHAR(12) | Да | — | Идентификационный номер налогоплательщика (магазина) | `store_dedup` | `rnn` | Прямое копирование |
| `name` | TEXT | Да | — | Название магазина | `store_dedup` | `name` | Прямое копирование |
| `company` | TEXT | Нет | — | Торговая компания | `store_dedup` | `company` | Прямое копирование |
| `address` | TEXT | Да | — | Адрес магазина | `store_dedup` | `address` | Прямое копирование |

#### `stg_transformed.hub_receipt`

| Поле | Тип данных | Обязательное | Ключ | Описание | Источник | Поле источника | Правило преобразования |
|---|---|---|---|---|---|---|---|
| `receipt_hash` | BYTEA | Да | PK | Хеш номера и даты чека | `receipt_dedup` | `receipt_hash` | Прямое копирование |
| `receipt_id` | VARCHAR(8) | Да | BK-компонент | Номер чека | `receipt_dedup` | `receipt_id` | Прямое копирование |
| `date_purchase` | TIMESTAMP | Да | BK-компонент | Дата покупки | `receipt_dedup` | `date_purchase` | Прямое копирование |
| `load_date` | TIMESTAMP | Да | — | Время загрузки | dbt runtime | — | `current_timestamp::timestamp` |
| `record_source` | TEXT | Да | — | Источник записи | dbt runtime | — | Ссылка на `receipt_dedup` |

#### `stg_transformed.sat_receipt`

PK-составной ключ: (`receipt_hash`, `load_date`). Связь `receipt_hash` — `hub_receipt.receipt_hash`.

| Поле | Тип данных | Обязательное | Ключ | Описание | Источник | Поле источника | Правило преобразования |
|---|---|---|---|---|---|---|---|
| `receipt_hash` | BYTEA | Да | FK/PK-компонент | Ссылка на хаб чека | `receipt_dedup` | `receipt_hash` | Прямое копирование |
| `load_date` | TIMESTAMP | Да | PK-компонент | Время загрузки атрибутов | dbt runtime | — | `current_timestamp::timestamp` |
| `record_source` | TEXT | Да | — | Источник записи | dbt runtime | — | Ссылка на `receipt_dedup` |
| `hash_diff` | BYTEA | Да | — | MD5 итоговой суммы | `receipt_dedup` | `total` | Хеширование MD5 |
| `total` | NUMERIC(12,2) | Да | — | Итоговая сумма чека | `receipt_dedup` | `total` | Прямое копирование |

#### `stg_transformed.hub_product`

| Поле | Тип данных | Обязательное | Ключ | Описание | Источник | Поле источника | Правило преобразования |
|---|---|---|---|---|---|---|---|
| `product_hash` | BYTEA | Да | PK | Хеш названия товара | `product_dedup` | `product_hash` | Прямое копирование |
| `name` | TEXT | Да | BK | Наименование товара | `product_dedup` | `name` | Прямое копирование |
| `load_date` | TIMESTAMP | Да | — | Время загрузки | dbt runtime | — | `current_timestamp::timestamp` |
| `record_source` | TEXT | Да | — | Источник записи | dbt runtime | — | Ссылка на `product_dedup` |

#### `stg_transformed.link_receipt_store`

| Поле | Тип данных | Обязательное | Ключ | Описание | Источник | Поле источника | Правило преобразования |
|---|---|---|---|---|---|---|---|
| `receipt_store_hash` | BYTEA | Да | PK | Хеш связи чека и магазина | `receipt_items` | `receipt_id`, `date_purchase`, `rnn` | Хеширование MD5 |
| `receipt_hash` | BYTEA | Да | FK | Ссылка на `hub_receipt` | `receipt_items` | `receipt_id`, `date_purchase` | Хеширование MD5 |
| `store_hash` | BYTEA | Да | FK | Ссылка на `hub_store` | `receipt_items` | `rnn` | Хеширование MD5 |
| `load_date` | TIMESTAMP | Да | — | Время загрузки связи | dbt runtime | — | `current_timestamp::timestamp` |
| `record_source` | TEXT | Да | — | Источник записи | dbt runtime | — | Ссылка на `receipt_items` |

#### `stg_transformed.link_receipt_product`

| Поле | Тип данных | Обязательное | Ключ | Описание | Источник | Поле источника | Правило преобразования |
|---|---|---|---|---|---|---|---|
| `receipt_product_hash` | BYTEA | Да | PK | Хеш связи чека, товара и цены | `receipt_items` | `receipt_hash`, `product_hash`, `price_per_item` | Хеширование MD5 |
| `receipt_hash` | BYTEA | Да | FK | Ссылка на `hub_receipt` | `receipt_items` | `receipt_id`, `date_purchase` | Хеширование MD5 |
| `product_hash` | BYTEA | Да | FK | Ссылка на `hub_product` | `receipt_items` | `product_name` | Хеширование MD5 |
| `load_date` | TIMESTAMP | Да | — | Время загрузки связи | dbt runtime | — | `current_timestamp::timestamp` |
| `record_source` | TEXT | Да | — | Источник записи | dbt runtime | — | Ссылка на `receipt_items` |

#### `stg_transformed.sat_receipt_product_line`

PK-составной ключ: (`receipt_product_hash`, `load_date`). Связь с `link_receipt_product.receipt_product_hash`.

| Поле | Тип данных | Обязательное | Ключ | Описание | Источник | Поле источника | Правило преобразования |
|---|---|---|---|---|---|---|---|
| `receipt_product_hash` | BYTEA | Да | FK/PK-компонент | Ссылка на товарную связь чека | `product_dedup` | `receipt_hash`, `product_hash`, `price_per_item` | Хеширование MD5 |
| `load_date` | TIMESTAMP | Да | PK-компонент | Время загрузки атрибутов | dbt runtime | — | `current_timestamp::timestamp` |
| `record_source` | TEXT | Да | — | Источник записи | dbt runtime | — | Ссылка на `product_dedup` |
| `hash_diff` | BYTEA | Да | — | MD5 количества, цены и суммы | `product_dedup` | `quantity`, `price_per_item`, `total_price` | Хеширование MD5 |
| `quantity` | NUMERIC(10,3) | Да | — | Количество товара | `product_dedup` | `quantity` | Прямое копирование |
| `price_per_item` | NUMERIC(12,2) | Да | — | Цена единицы товара | `product_dedup` | `price_per_item` | Прямое копирование |
| `total_price` | NUMERIC(12,2) | Да | — | Сумма товарной строки | `product_dedup` | `total_price` | Прямое копирование |


## 5. Правила историзации

| Параметр | Описание |
|---|---|
| Объекты историзации | `sat_receipt`, `sat_store`, `sat_receipt_product_line` |
| Тип историзации | Историзация вставками (insert-only) |
| Признак изменения | `hash_diff` с MD5 атрибутов |
| Дата начала действия | `load_date` |
| Дата окончания действия | Не используется; действующий набор определяется максимальным `load_date` |
| Новая строка | Добавляется, если для ключа нет той же строки или изменён `hash_diff` |
| Повторная загрузка | Не добавляется для хабов и линков с уже существующим ключом; для сателлитов проверяется отсутствие совпадающего `hash_diff` |
| Изменение атрибутов | Добавляется новая строка с новым `hash_diff` и новым `load_date` |
| Удаление в источнике | Явно не обрабатывается; soft-delete отсутствует |


## 6. Технические особенности загрузки

| Параметр | Описание |
|---|---|
| Оркестратор | Запуск через dbt/Airflow или внешнюю систему |
| Инструмент трансформации | dbt Core |
| База данных | PostgreSQL |
| Raw-модели | Представления над таблицей `stg_raw.receipts` |
| Prepared-модели | Представления над `receipt_items` |
| Core-модели | Инкрементальные модели с уникальными ключами и режимом append |
| Идемпотентность хабов и линков | Повторные записи пропускаются по уникальному hash-ключу |
| Идемпотентность сателлитов | Повторная версия пропускается при совпадении существующего `hash_diff` |
| Частота запуска | Не задана в dbt-конфигурации |
| Идентификатор загрузки | Не используется отдельный batch_id; применяется `load_date` |
| Повторная обработка | Поддерживается логикой incremental-моделей, но итоговое время и дата полностью формируются при выполнении |
