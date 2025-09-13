// 交通灯控制器 - 模块化设计
// 适用于GW48-CK开发板，搭载Cyclone III EP3C5E144C8
// 256Hz时钟输入，内部分频器产生1Hz定时

module traffic_light_controller_modular (
    input wire clk,              // PIN_88 - 256Hz外部时钟
    input wire rst_n,            // PIN_89 - 低电平复位
    input wire [7:0] keys,       // 模式5 - 8个按键输入
    output wire [7:0] leds,      // 模式5 - 8个LED输出
    output wire [3:0] seg1_bcd,  // BCD显示输出
    output wire [3:0] seg2_bcd,
    output wire [3:0] seg3_bcd,
    output wire [3:0] seg4_bcd,
    output wire [3:0] seg5_bcd,
    output wire [3:0] seg6_bcd,
    output wire [3:0] seg7_bcd,
    output wire [3:0] seg8_bcd,
    output wire speaker          // 音频输出
);

// 内部信号
wire one_hz_tick;
wire [7:0] key_press;
wire [2:0] current_state;
wire [1:0] work_mode;
wire [5:0] timer_value;
wire [5:0] green_time_setting;
wire pedestrian_req;
wire [7:0] led_control;
wire speaker_control;
wire [31:0] display_data;

// 模块实例化
clock_divider u_clock_divider (
    .clk(clk),
    .rst_n(rst_n),
    .one_hz_tick(one_hz_tick)
);

key_handler u_key_handler (
    .clk(clk),
    .rst_n(rst_n),
    .keys(keys),
    .key_press(key_press)
);

state_machine u_state_machine (
    .clk(clk),
    .rst_n(rst_n),
    .one_hz_tick(one_hz_tick),
    .key_press(key_press),
    .current_state(current_state),
    .work_mode(work_mode),
    .timer_value(timer_value),
    .green_time_setting(green_time_setting),
    .pedestrian_req(pedestrian_req)
);

led_controller u_led_controller (
    .clk(clk),
    .rst_n(rst_n),
    .current_state(current_state),
    .work_mode(work_mode),
    .timer_value(timer_value),
    .pedestrian_req(pedestrian_req),
    .led_control(led_control)
);

display_controller u_display_controller (
    .clk(clk),
    .rst_n(rst_n),
    .current_state(current_state),
    .work_mode(work_mode),
    .timer_value(timer_value),
    .green_time_setting(green_time_setting),
    .display_data(display_data)
);

audio_controller u_audio_controller (
    .clk(clk),
    .rst_n(rst_n),
    .current_state(current_state),
    .timer_value(timer_value),
    .speaker_control(speaker_control)
);

// 输出赋值
assign leds = led_control;
assign speaker = speaker_control;
assign {seg8_bcd, seg7_bcd, seg6_bcd, seg5_bcd, seg4_bcd, seg3_bcd, seg2_bcd, seg1_bcd} = display_data;

endmodule

// 时钟分频模块 - 从256Hz输入产生1Hz节拍
module clock_divider (
    input wire clk,
    input wire rst_n,
    output wire one_hz_tick
);

reg [7:0] counter;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        counter <= 8'd0;
    end else begin
        counter <= counter + 8'd1;
    end
end

assign one_hz_tick = (counter == 8'd255);

endmodule

// 按键处理模块 - 消抖和边沿检测
module key_handler (
    input wire clk,
    input wire rst_n,
    input wire [7:0] keys,
    output reg [7:0] key_press
);

reg [7:0] keys_prev;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        keys_prev <= 8'b0;
        key_press <= 8'b0;
    end else begin
        keys_prev <= keys;
        key_press <= keys & ~keys_prev;  // 上升沿检测
    end
end

endmodule

// 状态机模块 - 主控制逻辑
module state_machine (
    input wire clk,
    input wire rst_n,
    input wire one_hz_tick,
    input wire [7:0] key_press,
    output reg [2:0] current_state,
    output reg [1:0] work_mode,
    output reg [5:0] timer_value,
    output reg [5:0] green_time_setting,
    output reg pedestrian_req
);

// 状态定义
localparam S_NS_GREEN      = 3'd0;
localparam S_NS_YELLOW     = 3'd1;
localparam S_EW_GREEN      = 3'd2;
localparam S_EW_YELLOW     = 3'd3;
localparam S_ALL_RED       = 3'd4;
localparam S_PEDESTRIAN    = 3'd5;
localparam S_NIGHT_FLASH   = 3'd6;
localparam S_EMERGENCY     = 3'd7;

// 模式定义
localparam MODE_NORMAL     = 2'd0;
localparam MODE_MANUAL     = 2'd1;
localparam MODE_NIGHT      = 2'd2;
localparam MODE_EMERGENCY  = 2'd3;

// 定时参数
localparam TIME_GREEN_DEFAULT = 6'd20;
localparam TIME_YELLOW       = 6'd3;
localparam TIME_ALL_RED      = 6'd2;
localparam TIME_PEDESTRIAN   = 6'd15;
localparam MAX_GREEN_TIME    = 6'd60;
localparam MIN_GREEN_TIME    = 6'd5;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        current_state <= S_NS_GREEN;
        work_mode <= MODE_NORMAL;
        timer_value <= TIME_GREEN_DEFAULT;
        green_time_setting <= TIME_GREEN_DEFAULT;
        pedestrian_req <= 1'b0;
    end else begin
        // 处理按键
        if (key_press[0] && work_mode == MODE_NORMAL && !pedestrian_req) begin
            pedestrian_req <= 1'b1;
        end
        
        if (key_press[1]) begin  // 切换手动模式
            if (work_mode == MODE_NORMAL) begin
                work_mode <= MODE_MANUAL;
            end else if (work_mode == MODE_MANUAL) begin
                work_mode <= MODE_NORMAL;
                current_state <= S_NS_GREEN;
                timer_value <= green_time_setting;
            end
        end
        
        if (key_press[2] && work_mode == MODE_MANUAL) begin
            current_state <= S_NS_GREEN;
            timer_value <= 6'd99;
        end
        
        if (key_press[3] && work_mode == MODE_MANUAL) begin
            current_state <= S_EW_GREEN;
            timer_value <= 6'd99;
        end
        
        if (key_press[4] && green_time_setting < MAX_GREEN_TIME) begin
            green_time_setting <= green_time_setting + 6'd5;
        end
        
        if (key_press[5] && green_time_setting > MIN_GREEN_TIME) begin
            green_time_setting <= green_time_setting - 6'd5;
        end
        
        if (key_press[6]) begin  // 切换夜间模式
            if (work_mode == MODE_NIGHT) begin
                work_mode <= MODE_NORMAL;
                current_state <= S_NS_GREEN;
                timer_value <= green_time_setting;
            end else if (work_mode == MODE_NORMAL || work_mode == MODE_MANUAL) begin
                work_mode <= MODE_NIGHT;
                current_state <= S_NIGHT_FLASH;
                timer_value <= 6'd0;
            end
        end
        
        if (key_press[7]) begin  // 切换紧急模式
            if (work_mode == MODE_EMERGENCY) begin
                work_mode <= MODE_NORMAL;
                current_state <= S_NS_GREEN;
                timer_value <= green_time_setting;
            end else if (work_mode == MODE_NORMAL || work_mode == MODE_MANUAL) begin
                work_mode <= MODE_EMERGENCY;
                current_state <= S_EMERGENCY;
                timer_value <= 6'd88;
            end
        end
        
        // 1Hz节拍时的状态转换
        if (one_hz_tick) begin
            case (work_mode)
                MODE_NORMAL: begin
                    if (timer_value > 0) begin
                        timer_value <= timer_value - 6'd1;
                    end else begin
                        case (current_state)
                            S_NS_GREEN: begin
                                if (pedestrian_req) begin
                                    current_state <= S_PEDESTRIAN;
                                    timer_value <= TIME_PEDESTRIAN;
                                    pedestrian_req <= 1'b0;
                                end else begin
                                    current_state <= S_NS_YELLOW;
                                    timer_value <= TIME_YELLOW;
                                end
                            end
                            S_NS_YELLOW: begin
                                current_state <= S_ALL_RED;
                                timer_value <= TIME_ALL_RED;
                            end
                            S_ALL_RED: begin
                                current_state <= S_EW_GREEN;
                                timer_value <= green_time_setting;
                            end
                            S_EW_GREEN: begin
                                current_state <= S_EW_YELLOW;
                                timer_value <= TIME_YELLOW;
                            end
                            S_EW_YELLOW: begin
                                current_state <= S_NS_GREEN;
                                timer_value <= green_time_setting;
                            end
                            S_PEDESTRIAN: begin
                                current_state <= S_NS_GREEN;
                                timer_value <= green_time_setting;
                            end
                            default: begin
                                current_state <= S_NS_GREEN;
                                timer_value <= green_time_setting;
                            end
                        endcase
                    end
                end
                MODE_NIGHT: begin
                    timer_value <= 6'd0;
                end
                MODE_EMERGENCY: begin
                    timer_value <= 6'd88;
                end
                // MODE_MANUAL: 计时器不会自动改变
            endcase
        end
    end
end

endmodule

// LED控制模块
module led_controller (
    input wire clk,
    input wire rst_n,
    input wire [2:0] current_state,
    input wire [1:0] work_mode,
    input wire [5:0] timer_value,
    input wire pedestrian_req,
    output reg [7:0] led_control
);

// 闪烁控制信号
reg [5:0] flash_counter;
reg [3:0] fast_flash_counter;
wire flash_slow;
wire flash_fast;

// 状态定义（本地副本以提高可读性）
localparam S_NS_GREEN      = 3'd0;
localparam S_NS_YELLOW     = 3'd1;
localparam S_EW_GREEN      = 3'd2;
localparam S_EW_YELLOW     = 3'd3;
localparam S_ALL_RED       = 3'd4;
localparam S_PEDESTRIAN    = 3'd5;
localparam S_NIGHT_FLASH   = 3'd6;
localparam S_EMERGENCY     = 3'd7;
localparam MODE_NORMAL     = 2'd0;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        flash_counter <= 6'd0;
        fast_flash_counter <= 4'd0;
    end else begin
        fast_flash_counter <= fast_flash_counter + 4'd1;
        if (fast_flash_counter == 4'd15) begin
            flash_counter <= flash_counter + 6'd1;
        end
    end
end

assign flash_slow = flash_counter[0];
assign flash_fast = fast_flash_counter[3];

always @(*) begin
    led_control = 8'b10000000;  // LED7常亮（系统运行中）
    
    case (current_state)
        S_NS_GREEN: begin
            led_control[0] = 1'b0;  // 南北红灯关
            led_control[1] = 1'b0;  // 南北黄灯关
            led_control[2] = 1'b1;  // 南北绿灯开
            led_control[3] = 1'b1;  // 东西红灯开
            led_control[4] = 1'b0;  // 东西黄灯关
            led_control[5] = 1'b0;  // 东西绿灯关
        end
        S_NS_YELLOW: begin
            led_control[0] = 1'b0;
            led_control[1] = (timer_value == 1) ? flash_fast : 1'b1;
            led_control[2] = 1'b0;
            led_control[3] = 1'b1;
            led_control[4] = 1'b0;
            led_control[5] = 1'b0;
        end
        S_EW_GREEN: begin
            led_control[0] = 1'b1;
            led_control[1] = 1'b0;
            led_control[2] = 1'b0;
            led_control[3] = 1'b0;
            led_control[4] = 1'b0;
            led_control[5] = 1'b1;
        end
        S_EW_YELLOW: begin
            led_control[0] = 1'b1;
            led_control[1] = 1'b0;
            led_control[2] = 1'b0;
            led_control[3] = 1'b0;
            led_control[4] = (timer_value == 1) ? flash_fast : 1'b1;
            led_control[5] = 1'b0;
        end
        S_ALL_RED: begin
            led_control[0] = 1'b1;
            led_control[1] = 1'b0;
            led_control[2] = 1'b0;
            led_control[3] = 1'b1;
            led_control[4] = 1'b0;
            led_control[5] = 1'b0;
        end
        S_PEDESTRIAN: begin
            led_control[0] = 1'b1;
            led_control[1] = 1'b0;
            led_control[2] = 1'b0;
            led_control[3] = 1'b1;
            led_control[4] = 1'b0;
            led_control[5] = 1'b0;
            led_control[6] = (timer_value < 5) ? flash_fast : 1'b1;
        end
        S_NIGHT_FLASH: begin
            led_control[0] = 1'b0;
            led_control[1] = flash_slow;
            led_control[2] = 1'b0;
            led_control[3] = 1'b0;
            led_control[4] = flash_slow;
            led_control[5] = 1'b0;
        end
        S_EMERGENCY: begin
            led_control[0] = flash_fast;
            led_control[1] = 1'b0;
            led_control[2] = 1'b0;
            led_control[3] = flash_fast;
            led_control[4] = 1'b0;
            led_control[5] = 1'b0;
        end
    endcase
    
    // 行人请求指示器
    if (pedestrian_req && work_mode == MODE_NORMAL && current_state != S_PEDESTRIAN) begin
        led_control[6] = flash_slow;
    end else if (current_state != S_PEDESTRIAN) begin
        led_control[6] = 1'b0;
    end
end

endmodule

// 显示控制模块
module display_controller (
    input wire clk,
    input wire rst_n,
    input wire [2:0] current_state,
    input wire [1:0] work_mode,
    input wire [5:0] timer_value,
    input wire [5:0] green_time_setting,
    output reg [31:0] display_data
);

// 状态和模式定义
localparam S_NS_GREEN      = 3'd0;
localparam S_NS_YELLOW     = 3'd1;
localparam S_EW_GREEN      = 3'd2;
localparam S_EW_YELLOW     = 3'd3;
localparam S_ALL_RED       = 3'd4;
localparam S_PEDESTRIAN    = 3'd5;
localparam S_NIGHT_FLASH   = 3'd6;
localparam S_EMERGENCY     = 3'd7;

reg [3:0] seg1, seg2, seg3, seg4, seg5, seg6, seg7, seg8;

always @(*) begin
    // 默认值
    seg1 = 4'd1;  // 系统状态
    seg2 = 4'd3;  // 黄灯时间（固定为3）
    seg3 = green_time_setting % 10;
    seg4 = green_time_setting / 10;
    seg5 = {2'b00, work_mode[1:0]};  // 工作模式
    
    // 状态显示
    case (current_state)
        S_NS_GREEN, S_NS_YELLOW: seg6 = 4'd1;  // 南北方向
        S_EW_GREEN, S_EW_YELLOW: seg6 = 4'd2;  // 东西方向
        S_ALL_RED: seg6 = 4'd0;                // 全红
        S_PEDESTRIAN: seg6 = 4'd9;             // 行人
        S_NIGHT_FLASH: seg6 = 4'hF;            // 夜间
        S_EMERGENCY: seg6 = 4'hE;              // 紧急
        default: seg6 = 4'd0;
    endcase
    
    // 计时器显示
    if (timer_value > 99) begin
        seg8 = 4'd9;
        seg7 = 4'd9;
    end else begin
        seg8 = timer_value / 10;
        seg7 = timer_value % 10;
    end
    
    // 特殊状态指示器
    if (current_state == S_EMERGENCY) begin
        seg1 = 4'hE;
    end
    
    display_data = {seg8, seg7, seg6, seg5, seg4, seg3, seg2, seg1};
end

endmodule

// 音频控制模块
module audio_controller (
    input wire clk,
    input wire rst_n,
    input wire [2:0] current_state,
    input wire [5:0] timer_value,
    output reg speaker_control
);

reg [3:0] beep_counter;
reg [5:0] slow_counter;

// 状态定义
localparam S_NS_YELLOW     = 3'd1;
localparam S_EW_YELLOW     = 3'd3;
localparam S_PEDESTRIAN    = 3'd5;
localparam S_EMERGENCY     = 3'd7;
localparam TIME_YELLOW     = 6'd3;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        beep_counter <= 4'd0;
        slow_counter <= 6'd0;
    end else begin
        beep_counter <= beep_counter + 4'd1;
        if (beep_counter == 4'd15) begin
            slow_counter <= slow_counter + 6'd1;
        end
    end
end

always @(*) begin
    speaker_control = 1'b0;
    
    case (current_state)
        S_PEDESTRIAN: begin
            if (timer_value < 5) begin
                speaker_control = beep_counter[2];  // 快速蜂鸣
            end else if (timer_value < 10) begin
                speaker_control = beep_counter[3];  // 中速蜂鸣
            end else begin
                speaker_control = slow_counter[1] & beep_counter[3];  // 慢速蜂鸣
            end
        end
        
        S_NS_YELLOW, S_EW_YELLOW: begin
            if (timer_value == TIME_YELLOW - 1) begin
                speaker_control = 1'b1;  // 开始时单次蜂鸣
            end else if (timer_value == 1) begin
                speaker_control = beep_counter[3];  // 结束时快速蜂鸣
            end
        end
        
        S_EMERGENCY: begin
            speaker_control = beep_counter[3];  // 持续快速蜂鸣
        end
        
        default: begin
            speaker_control = 1'b0;
        end
    endcase
end

endmodule