package com.youkeda.dewu.exception;

public class StockNotEnoughException extends RuntimeException{
    public StockNotEnoughException(String message){
        super(message);
    }
}
