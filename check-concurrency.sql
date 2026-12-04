-- 并发压测结果检查
-- 注意：pd002 是 p001 的 42.5 码（product_id = 'p001'），不是 p002 的
USE `dewudb`;

SELECT '库存 pd002 (应=0)' AS item, CAST(`stock` AS CHAR) AS val FROM `product_detail` WHERE `id` = 'pd002'
UNION ALL SELECT '销量 p001 (应=起始+5)', CAST(`purchase_num` AS CHAR) FROM `product` WHERE `id` = 'p001'
UNION ALL SELECT '已支付订单数', CAST(COUNT(*) AS CHAR) FROM `order`
    WHERE `order_number` LIKE 'ORD20261106%' AND `status` = 'TRADE_PAID_SUCCESS'
UNION ALL SELECT '待支付订单数', CAST(COUNT(*) AS CHAR) FROM `order`
    WHERE `order_number` LIKE 'ORD20261106%' AND `status` = 'WAIT_BUYER_PAY';
