-- ============================================
-- ЗАВДАННЯ 4. Формування датасету транзакцій
-- ============================================

-- 4.1. Формуємо єдиний датасет транзакцій шляхом об'єднання
-- даних про користувачів, транзакції та тарифні плани

SELECT t.transaction_id,
       t.user_id,
       u.signup_date,
       u.country,
       u.platform,
       u.acquisition_channel,
       u.age_group,
       t.date AS transaction_date,
       t.transaction_type,
       t.amount_usd,
       t.campaign,
       t.plan_id,
       s.plan_name,
       s.duration_days,
       s.list_price_usd
FROM transactions t
LEFT JOIN users u ON t.user_id = u.user_id
LEFT JOIN subscription_plans s ON t.plan_id = s.plan_id;

-- Отриманий датасет використовується для подальшого аналізу
-- в Google Sheets:
-- 1. Когортний аналіз утримання користувачів.
-- 2. Конверсія Trial → Paid за країнами та каналами залучення.
-- 3. Юніт-економіка.
-- 4. Ефективність каналів залучення.