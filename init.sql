-- dw 电商项目建表脚本
-- 执行：cmd /c "docker exec -i mysql-comment mysql -uroot -p密码 --default-character-set=utf8mb4 < init.sql"

CREATE DATABASE IF NOT EXISTS `dewudb` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
USE `dewudb`;

-- 1. 商品表
CREATE TABLE `product` (
    `id`            VARCHAR(64)   NOT NULL COMMENT '主键',
    `name`          VARCHAR(255)  NOT NULL COMMENT '商品名',
    `price`         DECIMAL(10,2) NOT NULL COMMENT '价格',
    `purchase_num`  INT           DEFAULT 0 COMMENT '销量',
    `product_intro` TEXT          COMMENT '商品介绍',
    `product_imgs`  TEXT          COMMENT '图片地址（逗号分隔）',
    `gmt_created`   DATETIME      DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    `gmt_modified`  DATETIME      DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '修改时间',
    PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='商品表';

-- 2. 商品详情表
CREATE TABLE `product_detail`(
    `id` VARCHAR(64) NOT NULL COMMENT '主键',
    `product_id` VARCHAR(64) NOT NULL COMMENT '商品id',
    `price` DECIMAL(10,2) NOT NULL COMMENT '价格',
    `size` DECIMAL (4,1) NOT NULL COMMENT '尺寸',
    `stock` INT NOT NULL COMMENT '库存',
    `gmt_created` DATETIME DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    `gmt_modified` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '修改时间',
    PRIMARY KEY (`id`),
    KEY `idx_product_id`(product_id)
)ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='商品详情表';

CREATE TABLE `ykd_payment_record`(
    `id` VARCHAR(64) NOT NULL COMMENT '主键',
    `user_id` VARCHAR(64) NOT NULL COMMENT '用户id',
    `order_number` VARCHAR(64) NOT NULL COMMENT '订单号',
    `channel_payment_id` VARCHAR(64) NOT NULL COMMENT '支付渠道id',
    `channel_type` VARCHAR(64) NOT NULL COMMENT '支付渠道类型',
    `amount` DECIMAL(10,2) NOT NULL COMMENT '支付金额',
    `pay_type` VARCHAR(64) NOT NULL COMMENT '支付类型',
    `pay_status` VARCHAR(64) NOT NULL COMMENT '支付状态',
    `extend_str` VARCHAR(1024) DEFAULT NULL COMMENT '扩展字段',
    `pay_end_time` DATETIME DEFAULT NULL COMMENT '支付完成时间',
    `gmt_created` DATETIME DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    `gmt_modified` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '修改时间',
    PRIMARY KEY (`id`),
    KEY `idx_order_number` (`order_number`),
    KEY `idx_user_id` (`user_id`)
)ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='支付记录表';

CREATE TABLE `order` (
   `id`                 VARCHAR(64)   NOT NULL COMMENT '主键',
   `order_number`       VARCHAR(64)   NOT NULL COMMENT '订单号',
   `product_detail_id`  VARCHAR(64)   NOT NULL COMMENT '商品详情id',
   `user_id`            VARCHAR(64)   NOT NULL COMMENT '用户id',
   `total_price`        DECIMAL(10,2) NOT NULL COMMENT '订单总价',
   `status`             VARCHAR(32)   NOT NULL COMMENT '订单状态',
   `gmt_created`        DATETIME      DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
   `gmt_modified`       DATETIME      DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '修改时间',
   PRIMARY KEY (`id`),
     UNIQUE KEY `uk_order_number` (`order_number`),
     KEY `idx_user_id` (`user_id`),
    KEY `idx_product_detail_id` (`product_detail_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='订单表';

-- 4. 用户表
CREATE TABLE `user` (
                        `id`           VARCHAR(64)  NOT NULL COMMENT '主键',
                        `user_name`    VARCHAR(64)  NOT NULL COMMENT '登录名',
                        `pwd`          VARCHAR(128) NOT NULL COMMENT '密码',
                        `nick_name`    VARCHAR(64)  DEFAULT NULL COMMENT '昵称',
                        `avatar`       VARCHAR(512) DEFAULT NULL COMMENT '头像地址',
                        `gmt_created`  DATETIME     DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
                        `gmt_modified` DATETIME     DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '修改时间',
                        PRIMARY KEY (`id`),
                        UNIQUE KEY `uk_user_name` (`user_name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户表';