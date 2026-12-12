# Отчёт PULS — 12 декабря 2026

1. **Контракты переданы:** `root@91.108.239.4:62965:/opt/puls-contracts/`.
   `src/PulsMarketFactory.sol`, `src/PulsMarket.sol`, `foundry.toml`, тесты,
   `abi/PulsMarketFactory.json`, Arc build artifact, lock-файлы, зависимости,
   безопасный деплой-скрипт. Git-ветка не публиковалась; передача через SCP.
   Маркеты — записи mapping; ликвидность владельца не требуется. Комиссия
   200bps, immutable MAX_FEE500; fee snapshot; односторонний возврат1:1.
   При YES1/NO2 после комиссии выплаты2,96/2,98USDC, соответственно.

2. **Аудит:** 20/20 контрактных пунктов OK/исправлено, неприменимых нет;
   подробности `AUDIT_MAINNET.md`. Официальный Arc Foundry, network arc,
   Osaka,110passed/0failed/0skipped, fuzz1024; реальный mainnet fork5/5.
   Frontend security tests5/5, analyze clean. Дополнительный общий gas-report
   выявляет3 ограничения старого CPMM test harness; обычный полный прогон
   проходит, отдельный gas-report новой фабрики проходит5/5.
   Повторный analyze с agent_screen не выявил ошибок, но сообщил об уже
   существующем deprecated импорте flutter/material.dart (info).

3. **Деньги:** выполнен именно `python3 /opt/puls-memory/check_funds.py`
   на VPS, exit1. Полный неизменённый вывод в `check-funds.log`.
   SUI0/0,0119setup; WAL0/0,402backfill и0/12,06month; SUI0/0,2507month.
   Arc native0,001265USDC; ERC20 отображает ту же сумму с точностью6dp.
   Нужно0,095на фабрику,0,317на фабрику+37маркетов+37резолвов по checker.
   `preflight.log` подтверждает остановку после funds check.

4. **Деплой:** не выполнялся — средств недостаточно. Адреса новой фабрики
   и mainnet tx hashes нет. Подписей/отправки транзакций не было. Старый
   testnet адрес0x92c2fd35c0f1a501993be8e0fdae7caa34a8b80b на mainnet пуст.
   `audit-gate.json` закрепляет SHA256 исходников, скриптов, зависимостей,
   Arc artifact. Без совпадающего аудита и checker exit0 деплой запрещён
   скриптом; ключ загружается только после проверок и `--broadcast`.

5. **Память:** общая БД `/opt/puls-memory/.megamemory/knowledge.db`,
   parent_id=`puls-mainnet-migration`; итоговые ID в `memory-concepts.json`.
   Начальные understand выполнены; opencode MCP использует явный DB path.

6. **Блокеры:** пополнение средств; mainnet фабрика/37маркетов/live e2e;
   Hermes должен подключить новый ABI и identity(chain,factory,id) в API;
   UI нужно переключить с LMSR на pool multiplier, отключить sell.
   Текущий testnet external-wallet поток защищён проверкой membership
   доверенной фабрики перед approval; mainnet не включён. Агентам добавлена
   плашка `testnet only`. `/opt/puls-backend` не читался и не изменялся.
   Приватные ключи/seed не выводились; `.env` и keystore не передавались.
