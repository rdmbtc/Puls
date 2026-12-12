# PULS — сдача задачи №2, 13 декабря 2026

Контракты и frontend обновлены, проверки проходят. **Контрактный checklist закрыт на 22/22.** Живая интеграция остаётся ограничена старой testnet-фабрикой и двумя полями API, которые должен исправить Hermes. Mainnet-деплой не выполнялся.

## Контракты и ABI

- `multiplierBps(uint256 marketId, bool side)` возвращает коэффициент в bps с округлением вниз. Несуществующий ID, пустой и односторонний пул дают `0` без revert. При YES 1 / NO 2 USDC и fee 200 bps результат — **29600 / 14900**.
- `createMarkets(string[] questions, uint64[] deadlines)` доступен только owner при снятой паузе; принимает 1–50 записей с одинаковыми длинами массивов. Возвращает первый ID, создаёт `MarketCreated` для каждой записи; ошибка любой записи откатывает весь batch.
- `PulsMarket.sol` побайтно совпадает с принятой версией: `payout` и комиссия не изменены. Fee по умолчанию 200 bps, immutable `MAX_FEE = 500`; выхода до резолва нет.

Материалы: [diff фабрики](contracts.patch), [исходник](../../src/PulsMarketFactory.sol), [тесты](../../test/PulsMarketFactoryBatch.t.sol), [ABI](../../abi/PulsMarketFactory.json), [audit-gate.json](../audit-gate.json), [проверка пунктов 21–22](AUDIT_TASK2.md). Старая версия gate сохранена в `../task2-baseline/audit-gate.json`.

Обновлённые контракты, тесты, ABI, официальный Arc-артефакт и gate переданы в `root@91.108.239.4:62965:/opt/puls-contracts/`. Gate проверяет 22 уникальных пункта и SHA-256 соответствующих файлов локально и на VPS.

## Frontend и состояния транзакций

Маркеты, коэффициенты, пулы и preview читаются из `/api/pari/*`; frontend отображает значения API без расчёта коэффициентов из пулов. Wallet вызывает `bet(id, side, amount)` и `claim(id)`. Действий продажи до резолва нет. Рядом со ставкой размещено предупреждение о переменном коэффициенте и фиксации выплаты при резолве. Односторонний пул подписан «односторонний пул · возврат 1:1».

Три обязательных UI-состояния проверены: возврат 1:1, неактивный claim при нулевом preview, отсутствие кнопки после подтверждённого claim.

Исправлена повторная отправка после timeout: pending approval/bet/claim сохраняется до ожидания receipt и восстанавливается после перезагрузки. Кнопки остаются заблокированы до подтверждения или revert; receipt проверяется через закреплённый публичный Arc RPC. Состояния разделены по chain/factory/market/wallet; при смене кошелька preview и claim не переносятся. Pending approval не отправляет ставку автоматически.

Шапка адаптирована к узкому экрану; полный экран маркета проверен при ширине **320 px**. Плашка `TESTNET ONLY` находится у агентских блоков trade/bond/duel и не помечает всё приложение.

Код: `lib/data/pari/`, `lib/features/market/pari/pari_markets_screen.dart`, `lib/features/wallet/pari_wallet_bridge*`, `web/pari_wallet.js`, `lib/features/agent/widgets/agent_testnet_badge.dart`.

## Проверки

| Проверка | Результат | Вывод |
| --- | --- | --- |
| Официальный Arc Foundry `--network arc`, Osaka, fuzz 1024 | **121 passed, 0 failed, 0 skipped** | [arc-forge.log](arc-forge.log) |
| Arc build и экспорт ABI | Успешно | [arc-build.log](arc-build.log), [конфигурация](arc-config.json) |
| Flutter: API, claim, pending, смена кошелька, 320 px | **14 passed** | [flutter-tests.log](flutter-tests.log) |
| Node: wallet bridge, approval, receipt, повторная отправка | **8 passed** | [wallet-tests.log](wallet-tests.log) |
| Flutter release web | Сборка успешна | [flutter-build.log](flutter-build.log) |
| Focused Flutter analyze | Нет ошибок и предупреждений; 3 информационных замечания SDK об устаревшем material import | [flutter-analyze.log](flutter-analyze.log) |

Пять Arc-тестов используют read-only mainnet fork; изменения в них происходят только в локальной тестовой EVM. Это не mainnet-транзакции. Ограничение старого gas-report harness описано в [ARC_VALIDATION.md](../../ARC_VALIDATION.md).

## Скриншоты

Проверена реальная release-сборка с живым Pari API. На скриншотах сохранён текущий NO ×1.48 из API; это известное расхождение, описанное ниже. Транзакции через браузер не отправлялись.

- [Маркет, desktop](market-desktop.jpg).
- [Маркет, узкий экран](market-mobile.jpg).
- [Маркет, минимальная ширина 320 px](market-320.jpg).
- [Локальная плашка агентской экономики](agent-testnet.jpg).

Исправлен фон отдельного маршрута (`Scaffold.backgroundColor = t.bg`): текст и пулы читаемы без оболочки приложения. Все четыре изображения проверены в браузере; плашки TESTNET ONLY на экране маркета нет.

## Живые ограничения и передача Hermes

[Снимок пяти API-ответов и read-only RPC-проверок](api-live.json) подтверждает:

1. API возвращает YES ×2.96 / NO ×1.48. Неизменённая контрактная формула для NO даёт ×1.49: комиссия 0.02 с проигравшего YES-пула, выплата 2.98 на ставку 2. Клиент не подменяет ответ API.
2. Preview возвращает только `onChain`; нет `claimed`, ставок и точных micro-значений. Поэтому уже полученную выплату из другого браузера/устройства пока нельзя достоверно отличить от проигрыша. Локально подтверждённый claim и будущий `claimed: true` скрывают кнопку.
3. Существующая testnet-фабрика `0x6de2a2af6a3523fe09348e400e6524b9bd94b7ec` в chain `5042002` содержит прежний runtime 8567 байт. Селекторов новых методов нет, вызовы `multiplierBps(0, side)` revert. Новые методы подтверждены исходниками и тестами; существующий адрес от правки исходников не обновляется.

Запрос Hermes уже записан в общей памяти: `puls-mainnet-migration/backend-request-task2-pari-preview-claim-state-and-contract-multipliers`. Нужны обновлённая testnet-фабрика и перевод API на её `multiplierBps`, а также поля claim-состояния. `/opt/puls-backend` не изменялся. RPC provider token из API скрыт в приложенном evidence.

## Память и артефакты

Общая БД: `MEGAMEMORY_DB_PATH=/opt/puls-memory/.megamemory/knowledge.db`, parent `puls-mainnet-migration`. Созданы и подтверждены пять концептов; результаты MCP записаны в [memory-concepts.json](memory-concepts.json):

- `puls-mainnet-migration/rdm-task2-audit22-gate`
- `puls-mainnet-migration/rdm-task2-pari-api-frontend`
- `puls-mainnet-migration/rdm-task2-pending-transaction-locks`
- `puls-mainnet-migration/rdm-task2-agent-local-testnet-badges`
- `puls-mainnet-migration/rdm-task2-visual-acceptance-and-delivery`

Обновлён существующий `[BACKEND REQUEST]` с результатами живой проверки и необходимостью обновления testnet-фабрики. Существующий контрактный концепт ниже сохранён.

Пакет обновления: [puls-task2-update-2026-12-13.tgz](puls-task2-update-2026-12-13.tgz). Это дополнение к принятой сдаче №1: исходники, тесты, ABI/Arc artifact, gate, frontend, скриншоты и логи; зависимости из сдачи №1 сохраняются. Список файлов и хеши — [DELIVERY_SHA256SUMS](DELIVERY_SHA256SUMS). Пакет и итоговые материалы переданы в `/opt/puls-contracts/reports/task2/`; backend не затрагивается.

Существующий концепт контрактной части: `puls-mainnet-migration/rdm-task2-factory-multiplier-and-batch`.

Деньги и mainnet-деплой не входят в это продолжение задачи №2: mainnet ждёт финансирования. Никакие подписанные транзакции в рамках проверки не отправлялись.
