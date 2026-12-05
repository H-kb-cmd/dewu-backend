use dewudb
select order_number,
       status,
       gmt_created,
       timestampdiff(MINUTE, gmt_created, now()) as 超时分钟数
from `order`
where status = 'WAIT_BUYER_PAY'
order by gmt_created;
