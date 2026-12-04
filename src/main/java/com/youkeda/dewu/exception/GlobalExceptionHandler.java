package com.youkeda.dewu.exception;


import com.youkeda.dewu.model.Result;
import org.slf4j.LoggerFactory;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

import org.slf4j.Logger;

@RestControllerAdvice
public class GlobalExceptionHandler {
    private static final Logger logger = LoggerFactory.getLogger(GlobalExceptionHandler.class);


    // ② 处理业务异常：库存不足
    @ExceptionHandler(StockNotEnoughException.class)
    public Result<Void> handleStockNotEnough(StockNotEnoughException e){
        logger.warn("库存不足：{}",e.getMessage());
        Result<Void> result = Result.create();
        result.setCode("400");
        result.setMessage(e.getMessage());
        return result;

    }

    @ExceptionHandler(Exception.class)
    public Result<Void> handleException(Exception e){
        logger.error("系统异常", e);
        Result<Void> result = Result.create();
        result.setCode("500");
        result.setMessage("系统异常，请稍后重试");
        return result;
    }

    @ExceptionHandler(OrderNotFoundException.class)
    public Result<Void> handleOrderNotFoundException(OrderNotFoundException e){
        logger.error("订单不存在：{}",e.getMessage());
        return Result.<Void>create().setCode("404").setMessage(e.getMessage());
    }

    @ExceptionHandler(OrderStatusException.class)
    public Result<Void> handleOrderStatusException(OrderStatusException e){
        logger.warn("订单状态异常：{}",e.getMessage());
        return Result.<Void>create().setCode("400").setMessage(e.getMessage());
    }
    @ExceptionHandler(IllegalArgumentException.class)
    public Result<Void> handleIllegalArgumentException(IllegalArgumentException e){
        logger.warn("参数错误：{}",e.getMessage());
        return Result.<Void>create().setCode("400").setMessage(e.getMessage());
    }

}
