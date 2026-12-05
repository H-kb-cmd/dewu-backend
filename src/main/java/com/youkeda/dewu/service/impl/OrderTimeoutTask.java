package com.youkeda.dewu.service.impl;

import com.youkeda.dewu.dao.OrderDAO;
import com.youkeda.dewu.dataobject.OrderDO;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.util.List;

@Component
public class OrderTimeoutTask {

    private static final Logger logger = LoggerFactory.getLogger(OrderTimeoutTask.class);

    @Autowired
    private OrderDAO orderDAO;

    @Scheduled(cron = "0 0/1 * * * ?")// 每分钟的第 0 秒执行
    public void closeTimeoutOrders(){
        List<OrderDO> orders = orderDAO.selectTimeoutOrders();
        if (orders.isEmpty()){
            return;
        }
        int success = 0;
        int skip = 0;
        for(OrderDO order :orders){
            try {
                int rows = orderDAO.closeTimeoutOrders(order.getOrderNumber());
                if(rows==1){
                    success++;
                }else {
                    skip++;
                }
            }catch (Exception e){
                logger.warn("关闭订单失败,orderNumber={}",order.getOrderNumber());
            }
        }
        logger.info("扫描 {} 条，关闭 {} 条，跳过 {} 条", orders.size(), success, skip);
}
}
