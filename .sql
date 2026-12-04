select order_number,status from `order` where status in
 ('WAIT_BUYER_PAY', 'TRADE_PAID_SUCCESS') limit 5;