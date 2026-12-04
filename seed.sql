-- dw 项目测试数据（可重复执行，先清空再插入）
USE `dewudb`;

DELETE FROM `product_detail`;
DELETE FROM `product`;
DELETE FROM `order`;
DELETE FROM `ykd_payment_record`;
DELETE FROM `user`;

-- 商品：3 件
INSERT INTO `product` (`id`, `name`, `price`, `purchase_num`, `product_intro`, `product_imgs`) VALUES
('p001', 'Nike Air Force 1 白色', 799.00, 1520, '经典空军一号，头层牛皮，全掌气垫', 'af1-1.jpg,af1-2.jpg'),
('p002', 'Adidas Samba OG 黑白', 699.00, 2340, '复古德训鞋，麂皮鞋头，橡胶大底', 'samba-1.jpg,samba-2.jpg'),
('p003', 'New Balance 530 灰白', 629.00, 870, '老爹鞋造型，ABZORB 缓震中底', 'nb530-1.jpg,nb530-2.jpg');

-- 商品详情：每件商品 2 个尺码规格（库存是本次实验的关键字段）
INSERT INTO `product_detail` (`id`, `product_id`, `price`, `size`, `stock`) VALUES
('pd001', 'p001', 799.00, 41.0, 10),
('pd002', 'p001', 799.00, 42.5, 5),
('pd003', 'p002', 699.00, 40.0, 8),
('pd004', 'p002', 699.00, 42.0, 3),
('pd005', 'p003', 629.00, 41.0, 12),
('pd006', 'p003', 629.00, 43.0, 6);

-- 用户：1 个测试账号（密码明文，仅本地测试用）
INSERT INTO `user` (`id`, `user_name`, `pwd`, `nick_name`, `avatar`) VALUES
('u001', 'testuser', '123456', '测试用户', 'avatar1.jpg');

-- 验证
SELECT 'product' AS tbl, COUNT(*) AS cnt FROM `product`
UNION ALL SELECT 'product_detail', COUNT(*) FROM `product_detail`
UNION ALL SELECT 'user', COUNT(*) FROM `user`;
