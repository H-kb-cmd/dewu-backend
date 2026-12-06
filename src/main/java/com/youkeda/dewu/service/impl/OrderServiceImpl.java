package com.youkeda.dewu.service.impl;

import com.youkeda.dewu.dao.OrderDAO;
import com.youkeda.dewu.dataobject.OrderDO;
import com.youkeda.dewu.exception.OrderNotFoundException;
import com.youkeda.dewu.exception.OrderStatusException;
import com.youkeda.dewu.exception.StockNotEnoughException;
import com.youkeda.dewu.model.*;
import com.youkeda.dewu.param.QueryOrderParam;
import com.youkeda.dewu.service.OrderService;
import com.youkeda.dewu.service.ProductDetailService;
import com.youkeda.dewu.service.ProductService;
import com.youkeda.dewu.service.UserService;
import com.youkeda.dewu.util.UUIDUtils;
import org.apache.commons.lang3.StringUtils;
import org.redisson.api.RAtomicLong;

import org.redisson.api.RedissonClient;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.TimeUnit;
import java.util.stream.Collectors;

@Service
public class OrderServiceImpl implements OrderService {
    private static final Logger logger = LoggerFactory.getLogger(OrderServiceImpl.class);
    @Autowired
    private RedissonClient redisson;
    @Autowired
    private OrderDAO orderDAO;
    @Autowired
    private ProductDetailService productDetailService;
    @Autowired
    private UserService userService;
    @Autowired
    private ProductService productService;

    @Override
    public Order add(Order order) {

        if (order == null) {
            return null;
        }
        order.setId(UUIDUtils.getUUID());
        order.setStatus(OrderStatus.WAIT_BUYER_PAY);
        //生成唯一订单号
        order.setOrderNumber(createOrderNumber());
        OrderDO orderDO = new OrderDO(order);
        int insert = orderDAO.insert(orderDO);
        if (insert == 1) {
            return order;
        }
        return null;
    }

    @Override
    public Order getByOrderNumber(String orderNumber) {
        if (StringUtils.isEmpty(orderNumber)) {
            return null;
        }
        OrderDO orderDO = orderDAO.selectByOrderNumber(orderNumber);
        if (orderDO != null) {
            Order order = orderDO.convertToModel();
            return order;
        }
        return null;
    }



    @Override
    public Order updateProductPersonNumber(String orderNumber) {
        OrderDO orderDO = orderDAO.selectByOrderNumber(orderNumber);
        if (orderDO == null) {
            return null;
        }
        ProductDetail productDetail = productDetailService.get(orderDO.getProductDetailId());
        if (productDetail == null) {
            return null;
        }

        int rows = productDetailService.decreaseStock(productDetail.getId());
        if(rows==0){
            throw  new StockNotEnoughException(
                    "库存不足,订单号"+ orderNumber+",商品id"+productDetail.getId());

        }

        int numRows = productService.increasePurchaseNum(productDetail.getProductId());
        if(numRows==0){
            logger.warn("商品不存在，销量为累加，商品id={}",productDetail.getProductId());
        }

        return orderDO.convertToModel();
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public void paySuccess(String orderNumber) {
        int rows = orderDAO.markPaid(orderNumber);
        if(rows==0){
            logger.info("抢占处理权失败，订单可能已被处理={}", orderNumber);
            return;
        }
        // 抢到处理权才扣库存；扣库存失败会抛异常，事务回滚，状态回到待付款
        updateProductPersonNumber(orderNumber);


    }

    @Override
    public Order cancel(String orderNumber) {
        // ① 参数校验：空值连数据库都不用查
        if (StringUtils.isEmpty(orderNumber)) {
            throw new IllegalArgumentException("订单号不能为空");
        }

        // ② 先查一次：只为了给出准确的失败原因，并发安全不靠它
        OrderDO orderDO = orderDAO.selectByOrderNumber(orderNumber);
        if (orderDO == null) {
            throw new OrderNotFoundException("订单不存在：" + orderNumber);
        }

        // ③ 已经是关闭状态 → 重复取消，直接返回（幂等）
        if (OrderStatus.TRADE_CLOSED.toString().equals(orderDO.getStatus())) {
            logger.info("订单已关闭，重复取消直接返回，orderNumber={}", orderNumber);
            return orderDO.convertToModel();
        }
        // ④ 非待付款 → 拒绝
        if(!OrderStatus.WAIT_BUYER_PAY.toString().equals(orderDO.getStatus())){
            throw new OrderStatusException("订单状态不正确，不能取消，orderNumber="+orderNumber+",status="+orderDO.getStatus());

        }
        
        // ⑤ 条件更新：真正的并发安全在这一步
        int rows = orderDAO.cancelOrder(orderNumber);
        if(rows==0){
            logger.warn("取消失败，状态已被并发修改，orderNumber={}", orderNumber);
            throw new OrderStatusException("订单状态已变更，请刷新后重试");
        }
        // ⑥ 内存里的 DO 还是旧状态，手动同步后再转模型
        orderDO.setStatus(OrderStatus.TRADE_CLOSED.toString());
        return orderDO.convertToModel();



    }

    @Override
    public Order markPayFailed(String orderNumber) {
        // ① 参数校验：空订单号直接拒绝，连库都不查
        if (StringUtils.isEmpty(orderNumber)) {
            throw new IllegalArgumentException("订单号不能为空");
        }

        // ② 查一次：只为了给出准确原因，并发安全不靠它
        OrderDO orderDO = orderDAO.selectByOrderNumber(orderNumber);
        if (orderDO == null) {
            throw new OrderNotFoundException("订单不存在：" + orderNumber);
        }

        // ③ 已经是支付失败 → 重复回调，幂等返回
        if (OrderStatus.TRADE_PAID_FAILED.toString().equals(orderDO.getStatus())) {
            logger.info("订单已是支付失败，重复回调直接返回，orderNumber={}", orderNumber);
            return orderDO.convertToModel();
        }

        // ④ ★缺口 A：只允许"待付款 → 支付失败"，其余一律拒绝
        if (!OrderStatus.WAIT_BUYER_PAY.toString().equals(orderDO.getStatus())) {
            throw new OrderStatusException("当前状态不允许标记支付失败：" + orderDO.getStatus());
        }

        // ⑤ ★缺口 B：条件更新，真正的防线在 SQL 的 where 里
        int rows = orderDAO.markPayFailed(orderNumber);
        if (rows == 0) {
            logger.warn("标记支付失败失败，状态已被并发修改，orderNumber={}", orderNumber);
            throw new OrderStatusException("订单状态已变更，请刷新后重试");
        }

        // ⑥ 内存里的 DO 还是旧状态，手动同步后再返回
        orderDO.setStatus(OrderStatus.TRADE_PAID_FAILED.toString());
        return orderDO.convertToModel();
    }

    @Override
    public Paging<Order> queryRecentPaySuccess(QueryOrderParam queryOrderParam) {
        Paging<Order> result = new Paging<>();

        if (queryOrderParam == null) {
            queryOrderParam = new QueryOrderParam();
        }

        int counts = orderDAO.selectCounts(queryOrderParam);

        if (counts < 1) {
            result.setTotalCount(0);
            return result;
        }
        List<OrderDO> orderDOS = orderDAO.pageQuery(queryOrderParam);
        List<Order> orders = new ArrayList<>();
        List<String> productDetailIds = new ArrayList<>();
        List<Long> userIds = new ArrayList<>();
        for (OrderDO orderDO : orderDOS) {
            orders.add(orderDO.convertToModel());
            productDetailIds.add(orderDO.getProductDetailId());
            userIds.add(Long.parseLong(orderDO.getUserId()));
        }
        List<User> users = userService.queryUser(userIds);
        List<ProductDetail> productDetails = productDetailService.queryProductDetail(productDetailIds);
        Map<String, ProductDetail> productDetailMap = productDetails.stream().collect(
            Collectors.toMap(ProductDetail::getId, t -> t));
        Map<Long, User> userMap = users.stream().collect(Collectors.toMap(User::getId, t -> t));

        for (Order order : orders) {
            order.setProductDetail(productDetailMap.get(order.getProductDetailId()));
            order.setUser(userMap.get(Long.parseLong(order.getUserId())));
        }
        result.setData(orders);
        result.setTotalCount(counts);
        result.setPageNum(orders.size());
        result.setPageSize(queryOrderParam.getPageSize());
        result.setTotalPage(orders.size() / queryOrderParam.getPageNum());
        return result;
    }

    /**
     * 生成唯一订单号
     *
     * @return String
     */
    private String createOrderNumber() {
        LocalDateTime localDateTime = LocalDateTime.now();
        DateTimeFormatter dtf2 = DateTimeFormatter.ofPattern("yyyyMMddHHmmssSSS");
        String date = dtf2.format(localDateTime);
        RAtomicLong aLong = redisson.getAtomicLong("myOrderPartNum" + date);
        aLong.expire(10, TimeUnit.SECONDS);
        long count = aLong.incrementAndGet();
        String orderId = date + count;
        return orderId;
    }
}
