-- 并发压测数据：20 笔订单抢同一个商品规格（pd002 只有 5 件库存）
USE `dewudb`;

DELETE FROM `order` WHERE `order_number` LIKE 'ORD20261106%';

-- 库存重置为 5，销量重置为 1520
-- 注意：pd002 的 product_id 是 p001（Nike 的 42.5 码），要改 p001 的销量
UPDATE `product_detail` SET `stock` = 5 WHERE `id` = 'pd002';
UPDATE `product` SET `purchase_num` = 1520 WHERE `id` = 'p001';

-- 20 笔待支付订单，全部指向 pd002
INSERT INTO `order` (`id`, `order_number`, `product_detail_id`, `user_id`, `total_price`, `status`) VALUES
('oc01', 'ORD2026110601', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc02', 'ORD2026110602', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc03', 'ORD2026110603', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc04', 'ORD2026110604', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc05', 'ORD2026110605', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc06', 'ORD2026110606', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc07', 'ORD2026110607', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc08', 'ORD2026110608', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc09', 'ORD2026110609', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc10', 'ORD2026110610', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc11', 'ORD2026110611', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc12', 'ORD2026110612', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc13', 'ORD2026110613', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc14', 'ORD2026110614', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc15', 'ORD2026110615', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc16', 'ORD2026110616', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc17', 'ORD2026110617', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc18', 'ORD2026110618', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc19', 'ORD2026110619', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY'),
('oc20', 'ORD2026110620', 'pd002', 'u001', 699.00, 'WAIT_BUYER_PAY');

SELECT '待支付订单数' AS item, CAST(COUNT(*) AS CHAR) AS val FROM `order` WHERE `order_number` LIKE 'ORD20261106%'
UNION ALL SELECT '起始库存', CAST(`stock` AS CHAR) FROM `product_detail` WHERE `id` = 'pd002'
UNION ALL SELECT '起始销量', CAST(`purchase_num` AS CHAR) FROM `product` WHERE `id` = 'p001';
