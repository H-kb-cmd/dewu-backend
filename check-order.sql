use dewudb;

select order_number, status
from `order`
where status in ('TRADE_PAID_SUCCESS', 'WAIT_BUYER_PAY')
order by status;
