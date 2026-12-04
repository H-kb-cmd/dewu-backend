-- 造一笔待支付订单，用于验证支付回调扣库存
USE `dewudb`;

DELETE FROM `order` WHERE `order_number` = 'ORD20261105001';

INSERT INTO `order` (`id`, `order_number`, `product_detail_id`, `user_id`, `total_price`, `status`)
VALUES ('o001', 'ORD20261105001', 'pd001', 'u001', 799.00, 'WAIT_BUYER_PAY');

-- 重置库存，保证每次实验起点一致
UPDATE `product_detail` SET `stock` = 10 WHERE `id` = 'pd001';
UPDATE `product` SET `purchase_num` = 1520 WHERE `id` = 'p001';

-- 打印当前状态
SELECT '订单' AS item, `order_number` AS val FROM `order` WHERE `order_number` = 'ORD20261105001'
UNION ALL SELECT '库存', CAST(`stock` AS CHAR) FROM `product_detail` WHERE `id` = 'pd001'
UNION ALL SELECT '销量', CAST(`purchase_num` AS CHAR) FROM `product` WHERE `id` = 'p001';
