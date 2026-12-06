# dw — 得物风格电商后端

Spring Boot 单体应用，核心是**订单与支付的并发安全**。

这个项目不是为了堆功能，而是把「同一件商品被 20 个人同时抢」「同一个回调被重复推送」「同一个订单被重复取消」这三类真实并发问题，逐一用实验验证过。

## 技术栈

| 层 | 选型 |
|---|---|
| 框架 | Spring Boot 2.3 / Spring MVC |
| 持久层 | MyBatis（XML 手写 SQL）+ Druid 连接池 |
| 数据库 | MySQL 8（InnoDB） |
| 缓存与锁 | Redis + Redisson |
| 支付 | 支付宝沙箱 |

## 核心设计

### 一、扣库存：四种方案的实测对比

同一个场景：库存 5 件、20 笔订单、两个应用实例、在「读」和「写」之间插入 100ms 延迟放大竞争窗口。

| 方案 | 实例数 | 库存 | 销量 | 支付成功 | 结论 |
|---|---|---|---|---|---|
| `synchronized` | 1 | 0 | 1525 | 5 | 正确 |
| `synchronized` | 2 | 0 | 1525 | **10** | **超卖一倍** |
| Redisson 分布式锁 | 2 | 0 | 1525 | 5 | 正确 |
| **无锁 + 原子 SQL** | 2 | 0 | 1525 | 5 | 正确，代码最少 |

`synchronized` 双实例超卖的原因是：锁是 JVM 内的对象，两个 JVM 各有一把，各自卖各自的 5 件。

最终选型不是 Redis 锁，而是把「判断 + 修改」压进一条 SQL：

```sql
update product_detail
set stock = stock - 1, gmt_modified = now()
where id = #{id} and stock > 0
```

影响行数为 0 就说明卖完了，直接抛业务异常。数据库的行锁保证了原子性，不需要额外引入任何中间件。

> **结论：能用一条 SQL 表达「判断 + 修改」时，优先用数据库自身的原子性。只有当操作跨多张表、需要跨服务互斥、或逻辑无法用 SQL 表达时，才需要 Redis 分布式锁。**

### 二、支付回调的幂等

支付宝回调会重复推送。处理入口先判断订单状态：

```java
if ("TRADE_SUCCESS".equals(status)) {
    if (OrderStatus.TRADE_PAID_SUCCESS == order.getStatus()) {
        logger.info("重复回调，跳过处理，orderNumber={}", orderNum);
        return result;
    }
    orderService.paySuccess(orderNum);   // @Transactional
}
```

上面的判断能挡住**串行**的重复回调，但挡不住**并发**——两个回调同时到达时，都会查到"待支付"并继续往下走，结果是库存被扣两次。

#### 并发场景的缺陷与修复

修复思路是**先抢占处理权，再执行副作用**：把状态判断写进 update 的 where，谁改成功谁才配扣库存。

```xml
<update id="markPaid" parameterType="java.lang.String">
    update `order`
    set status = 'TRADE_PAID_SUCCESS', gmt_modified = now()
    where order_number = #{orderNumber,jdbcType=VARCHAR}
      and status = 'WAIT_BUYER_PAY'
</update>
```

```java
@Transactional(rollbackFor = Exception.class)
public void paySuccess(String orderNumber) {
    int rows = orderDAO.markPaid(orderNumber);
    if (rows == 0) {
        logger.info("抢占处理权失败，订单可能已被处理，orderNumber={}", orderNumber);
        return;
    }
    updateProductPersonNumber(orderNumber);   // 抢到才扣库存，失败则整体回滚
}
```

顺序不能反。如果先扣库存再改状态，两个请求都会扣成功，而改状态本身是幂等的，从结果上看不出来——bug 就藏起来了。

**验证**：10 个并发回调打同一订单，库存从 9 变为 8；日志中 1 条 `Updates: 1`、9 条 `Updates: 0`。

#### 交易关闭回调的状态校验

`TRADE_CLOSED` 分支原本直接调用通用的 `updateOrderStatus`，SQL 是 `where id = ?`，
没有任何状态条件。于是——**一个已支付成功的订单，收到一条关闭通知，会被直接改成支付失败。**

这个问题在真实业务里会触发：支付宝在**全额退款**后也会把交易置为 `TRADE_CLOSED`。
代码把"退款"误判成了"支付失败"。

修复方式与取消订单统一：新增专用方法 `markPayFailed`，把前置状态写进 where。

```xml
<update id="markPayFailed">
    update `order` set status = 'TRADE_PAID_FAILED', gmt_modified = now()
    where order_number = #{orderNumber} and status = 'WAIT_BUYER_PAY'
</update>
```

同时**删掉了通用的 `updateOrderStatus`** —— 一个能把订单改成任意状态的通用方法，本身就是隐患。

```java
if ("TRADE_CLOSED".equals(status)) {
    try {
        orderService.markPayFailed(orderNum);
    } catch (OrderStatusException e) {
        logger.warn("状态不允许标记支付失败，跳过，orderNumber={}", orderNum);
        return result;   // 仍返回 success，避免支付宝反复重推
    }
}
```

**验证**：`ORD2026110614`、`0615`、`0617` 三个已支付订单发出关闭回调后，状态全部保持 `TRADE_PAID_SUCCESS`，
日志输出 warn；待付款订单收到同样的回调则正常变为 `TRADE_PAID_FAILED`。

> 注意这里的返回语义：HTTP 返回 `success`，但业务被拒绝。**返回 success 是为了让支付宝停止重推，不代表修改成功。**

### 三、取消订单：条件更新而非分布式锁

业务规则：只有待付款的订单能取消，取消后变已关闭；重复取消要幂等（用户会重复点按钮）。

实现只有一条带条件的 SQL：

```xml
<update id="cancelOrder">
    update `order`
    set status = 'TRADE_CLOSED', gmt_modified = now()
    where order_number = #{orderNumber}
      and status = 'WAIT_BUYER_PAY'
</update>
```

一条 SQL 同时解决两件事：**并发安全**（行锁 + 条件不匹配则影响 0 行）和**幂等**（目标状态达成后再改也不会出错）。

Java 层先 `select` 一次，但它的作用**不是**做安全判断，而是把 `rows == 0` 的三种情况区分开：订单不存在 / 状态不允许 / 并发冲突。查出来的数据只用来生成错误信息，真正的裁决永远是那条 SQL。

**并发验证**：临时在「查完」和「改」之间插入 2 秒延迟，放大竞争窗口，两个请求同时打同一个订单。日志显示两个 Tomcat 线程在同一毫秒都进入了 update：

```
20:04:32.361  [exec-1]  <== Updates: 1
20:04:32.382  [exec-2]  <== Updates: 0
```

一个成功、一个返回「状态已变更」。这证明：Java 里的 if 判断不能作为并发防线，因为它和 update 之间存在时间窗口；只有把条件写进 SQL 的 where，判断和修改才不可分割。

### 四、超时关单：定时任务 + 条件更新

需求：订单创建 30 分钟未支付，自动关闭。

实现是一分钟一次的定时扫描：

```java
@Scheduled(cron = "0 0/1 * * * ?")
public void closeTimeoutOrders() {
    List<OrderDO> orders = orderDAO.selectTimeoutOrders();
    for (OrderDO order : orders) {
        orderDAO.closeTimeoutOrder(order.getOrderNumber());
    }
}
```

关单用的还是条件更新，只是多了一个时间条件：

```xml
<update id="closeTimeoutOrder">
    update `order` set status = 'TRADE_CLOSED', gmt_modified = now()
    where order_number = #{orderNumber}
      and status = 'WAIT_BUYER_PAY'
      and gmt_created &lt; DATE_SUB(now(), INTERVAL 30 MINUTE)
</update>
```

三个设计取舍：

**一、不需要分布式锁。** 双实例同时扫描同一批订单是安全的——两边都执行 UPDATE，只有一条能匹配 `status = 'WAIT_BUYER_PAY'`，另一个影响 0 行。这和取消订单是同一个模式。

**二、时间条件用数据库时钟算。** `DATE_SUB(now(), INTERVAL 30 MINUTE)` 而不是在 Java 里算好后传参：应用服务器和数据库的时钟可能不一致（容器时区尤其容易差 8 小时）。

**三、异常不中断整批。** `try-catch` 放在循环内部而不是外面，一条订单失败不影响其余 9 条。单条也不需要事务——它们是彼此独立的业务。

**验证**：库里 10 条超时订单，一次扫描全部关闭，日志中 10 次 `Updates: 1`，下一分钟扫描结果为 0 条。

> 这个功能和取消订单的区别：取消是用户主动触发、需要区分失败原因（订单不存在 / 状态不对 / 并发冲突），所以要先 select 一次；超时关单是系统行为，不需要给用户解释，直接条件 UPDATE 即可。

### 五、统一异常处理

`@RestControllerAdvice` 把业务异常转成统一的 `Result` 结构：

| 异常 | code | 场景 |
|---|---|---|
| `OrderNotFoundException` | 404 | 订单不存在 |
| `OrderStatusException` | 400 | 状态不允许操作 |
| `IllegalArgumentException` | 400 | 参数校验失败 |
| `StockNotEnoughException` | 400 | 库存不足 |
| `Exception` | 500 | 兜底，返回固定文案不暴露堆栈 |

## 接口

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | `/api/order/add` | 下单 |
| POST | `/api/order/cancel?orderNumber=` | 取消订单（条件更新） |
| GET | `/api/order/queryrecentpaysuccess` | 查询支付成功订单 |
| POST | `/controller/pay/alipaycallback` | 支付宝回调 |

## 本地运行

```bash
# 1. 启动依赖
docker run -d --name mysql-comment -e MYSQL_ROOT_PASSWORD=你的密码 -p 3306:3306 mysql:8
docker run -d --name redis-dw -p 6379:6379 redis

# 2. 建库建表
# 执行 init.sql

# 3. 配置数据库连接
# 修改 src/main/resources/application.properties

# 4. 启动
mvn spring-boot:run
```

## 目录结构

```
src/main/java/com/youkeda/dewu/
├── api/            Controller（REST 接口）
├── service/        业务接口 + impl
├── dao/            MyBatis Mapper 接口
├── dataobject/     数据库对象（DO），与表结构一一对应
├── model/          业务模型，返回给前端
├── param/          请求参数封装
└── exception/      自定义异常 + 全局处理器
```
