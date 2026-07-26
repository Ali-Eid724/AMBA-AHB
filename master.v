module AHB_LITE_MASTER (
    input logic Hclk,
    input logic Hresetn,
    input logic Hwrite_in,
    input logic [31:0] Hrdata,
    input logic Hready,
    input logic Hresp,
    input logic start,
    input logic burst,
    input logic [31:0] Haddr_in,
    input logic [31:0] Hwdata_in,
    input logic [2:0] Hsize_in,
    input logic [2:0] Hburst_in,
    output logic [31:0] Haddr,
    output logic Hwrite,
    output logic [31:0] Hwdata,
    output logic [1:0] Htrans,
    output logic [2:0] Hsize,
    output logic [2:0] Hburst,
    output logic [3:0] Hprot,
    output logic Hmastlock
);

localparam IDLE = 2'b00;
localparam busy = 2'b01;
localparam NON_SEQ = 2'b10;
localparam SEQ = 2'b11;

parameter single = 3'b000;
parameter incr = 3'b001;
parameter incr4 = 3'b011;
parameter incr8 = 3'b101;
parameter incr16 = 3'b111;

localparam incr4_beats = 3;
localparam incr8_beats = 7;
localparam incr16_beats = 15;

logic [3:0] burst_count;
logic [31:0] Hwdata_reg;
logic [3:0] addr_inc;

logic [1:0] current_state, next_state;

// size
always@(*) begin
    case(Hsize_in)
        3'b000: addr_inc = 4'd1;
        3'b001: addr_inc = 4'd2;
        3'b010: addr_inc = 4'd4;
        3'b011: addr_inc = 4'd8;
        default: addr_inc = 4'd4;
    endcase
end

// state machine
always_ff @(posedge Hclk or negedge Hresetn) begin
    if(!Hresetn) begin
        current_state <= IDLE;
    end else begin
        current_state <= next_state;
    end
end

// FSM logic
always_comb begin
    next_state = current_state;
    case(current_state)
        IDLE: begin
            if(start && Hready)
                next_state = busy;
            else 
                next_state = IDLE;
        end
        busy: begin
            if(~start || Hresp )
              next_state = IDLE;
            else if(start && burst && Hready)
              next_state = (burst_count > 0) ? SEQ : NON_SEQ;
            else
              next_state = busy;
        end
        NON_SEQ: begin
            if(~start || Hresp)
             next_state = IDLE;
            else if(start && burst && Hready)
             next_state = (burst_count > 0) ? SEQ : NON_SEQ;
            else if(start && burst && ~Hready)
             next_state = busy;
            else
             next_state = NON_SEQ;
        end
        SEQ: begin
        if (~start || Hresp || burst_count == 0)
                    next_state = IDLE;
                else if (start && burst && ~Hready)
                    next_state = busy;
                else if (!burst)
                    next_state = NON_SEQ;
                else next_state = SEQ;
        end
    endcase
end

always_ff @(posedge Hclk or negedge Hresetn) begin
        if (!Hresetn)
            burst_count <= 0;
        else begin
            case (current_state)
                IDLE:
                    if (start && Hready)
                        burst_count <= (Hburst_in == incr4)  ? incr4_beats :
                                         (Hburst_in == incr8)  ? incr8_beats :
                                         (Hburst_in == incr16) ? incr16_beats : 0;
                SEQ:
                    if (Hready && burst_count > 0)
                        burst_count <= burst_count - 1;
            endcase
        end
    end
 // Write data handling
    always @(posedge Hclk or negedge Hresetn) begin
        if (!Hresetn) begin
            Hwdata_reg <= 0;
            Hwdata <= 0;
        end else if (Hready && !Hwrite) begin
            if (current_state == NON_SEQ) begin
                Hwdata_reg <= Hwdata_in;
                Hwdata     <= Hwdata_in;
            end else if (current_state == SEQ) begin
                Hwdata_reg <= Hwdata_in;
                Hwdata     <= Hwdata_reg;
            end
        end
    end
    // FSM Output logic
    always @(posedge Hclk or negedge Hresetn) begin
        if (!Hresetn) begin
            Haddr     <= 0;
            Hburst    <= 0;
            Hmastlock <= 0;
            Hprot     <= 0;
            Hsize    <= 0;
            Htrans    <= 0;
            Hwrite    <= 0;
        end else begin
            case (current_state)
                IDLE: begin
                    Htrans <= IDLE;
                    if (Hready && start) begin
                        Hwrite <= Hwrite_in;
                        Hsize  <= Hsize_in;
                        Hburst <= burst ? Hburst_in : single;
                        Haddr  <= Haddr_in;
                    end
                end
                busy:
                    Htrans <= busy;
                NON_SEQ: begin
                    Htrans <= NON_SEQ;
                    if (Hready && start) begin
                        Hwrite <= Hwrite_in;
                        Hsize  <= Hsize_in;
                        Hburst <= burst ? Hburst_in : single;
                        if (burst && burst_count > 0)
                            Haddr <= Haddr + addr_inc;
                    end
                end
                SEQ: begin
                    Htrans <= SEQ;
                    if (Hready)
                        Haddr <= Haddr + addr_inc;
                end
            endcase
        end
    end

endmodule
