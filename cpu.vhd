-- cpu.vhd: Simple 8-bit CPU (BrainFuck interpreter)
-- Copyright (C) 2025 Brno University of Technology,
--                    Faculty of Information Technology
-- Author(s): xkonarm00 <login AT stud.fit.vutbr.cz>
--
library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_arith.all;
use ieee.std_logic_unsigned.all;

-- ----------------------------------------------------------------------------
--                        Entity declaration
-- ----------------------------------------------------------------------------
entity cpu is
 port (
   CLK   : in std_logic;  -- hodinovy signal
   RESET : in std_logic;  -- asynchronni reset procesoru
   EN    : in std_logic;  -- povoleni cinnosti procesoru
 
   -- synchronni pamet RAM
   DATA_ADDR  : out std_logic_vector(12 downto 0); -- adresa do pameti
   DATA_WDATA : out std_logic_vector(7 downto 0); -- mem[DATA_ADDR] <- DATA_WDATA pokud DATA_EN='1'
   DATA_RDATA : in std_logic_vector(7 downto 0);  -- DATA_RDATA <- ram[DATA_ADDR] pokud DATA_EN='1'
   DATA_RDWR  : out std_logic;                    -- cteni (1) / zapis (0)
   DATA_EN    : out std_logic;                    -- povoleni cinnosti
   
   -- vstupni port
   IN_DATA   : in std_logic_vector(7 downto 0);   -- IN_DATA <- stav klavesnice pokud IN_VLD='1' a IN_REQ='1'
   IN_VLD    : in std_logic;                      -- data platna
   IN_REQ    : out std_logic;                     -- pozadavek na vstup data
   
   -- vystupni port
   OUT_DATA : out  std_logic_vector(7 downto 0);  -- zapisovana data
   OUT_BUSY : in std_logic;                       -- LCD je zaneprazdnen (1), nelze zapisovat
   OUT_INV  : out std_logic;                      -- pozadavek na aktivaci inverzniho zobrazeni (1)
   OUT_WE   : out std_logic;                      -- LCD <- OUT_DATA pokud OUT_WE='1' a OUT_BUSY='0'

   -- stavove signaly
   READY    : out std_logic;                      -- hodnota 1 znamena, ze byl procesor inicializovan a zacina vykonavat program
   DONE     : out std_logic                       -- hodnota 1 znamena, ze procesor ukoncil vykonavani programu (narazil na instrukci halt)
 );
end cpu;


-- ----------------------------------------------------------------------------
--                      Architecture declaration
-- ----------------------------------------------------------------------------
architecture behavioral of cpu is
	
	signal test_signal: std_logic;

	-- count
	signal cnt_dec: std_logic;
      	signal cnt_inc: std_logic;
	signal cnt_iszero: std_logic;
	signal cnt: std_logic_vector(15 downto 0) := (others => '0');

	-- pointer
	signal ptr_dec: std_logic;
	signal ptr_inc: std_logic;
	signal ptr: std_logic_vector(12 downto 0);

	-- program counter
	signal prc_inc: std_logic;
	signal prc_dec: std_logic;
	signal prc: std_logic_vector(12 downto 0);

	-- multiplexory
	signal mx1_select: std_logic;
	signal mx2_select: std_logic_vector(2 downto 0);

	-- FSM
	type state is (idle, fetch, startfetch, decode, halt, programbounds,
			moveright, moveleft, increment, decrement,
			increment2, decrement2, storeHex,
			print, print2, input, inputwaitdone, forstart, forend, forcmp, forskip, forcmpend, forendskip,
			dostart, doend, doendcmp, doendagain, doendload,
			nothing);

       	signal pstate: state := idle;
	signal nstate: state;

	signal atsymbolfound: std_logic := '0';
	signal atsymbolfoundset: std_logic := '0';
	signal atsymbolfoundreset: std_logic := '0';

	signal readynow: std_logic := '0';
	signal donenow: std_logic := '0';

	signal storedInc: std_logic_vector(7 downto 0);

	begin
		-- program counter process

		PROGRAM_COUNTER: process (CLK, RESET)
		begin
			if (RESET = '1') then
				prc <= (others => '0');
			elsif (rising_edge(CLK)) then
				if (prc_inc = '1') then
					prc <= prc + 1;
				elsif (prc_dec = '1') then
					prc <= prc - 1;
				end if;
			end if;
		end process;

		-- loop/while counter process

		COUNTER: process (CLK, RESET)
		begin
			if (RESET = '1') then
				cnt <= (others => '0');
			elsif (rising_edge(CLK)) then
				if (cnt_inc = '1') then
					cnt <= cnt + 1;
				elsif (cnt_dec = '1') then
					cnt <= cnt - 1;
				end if;
			end if;
		end process;

		COUNTDOWN: process (cnt)
		begin
			if (cnt = X"00") then
				cnt_iszero <= '1';
			else
				cnt_iszero <= '0';
			end if;
		end process;

		-- pointer process

		POINTER: process (CLK, RESET)
		begin
			if (RESET = '1') then
				ptr <= (others => '0');
			elsif (rising_edge(CLK)) then
				if (ptr_inc = '1') then
					ptr <= ptr + 1;
				elsif(ptr_dec = '1') then
					ptr <= ptr - 1;
				end if;
			end if;
		end process;
		
		-- multiplexor procesess

		MX1: process (mx1_select, prc, ptr)
		begin 
			if (mx1_select = '1') then
				DATA_ADDR <= ptr;
			elsif (mx1_select = '0') then
				DATA_ADDR <= prc;
			end if;
		end process;

		MX2: process (mx2_select, IN_DATA, DATA_RDATA, storedInc)
		begin 
			case mx2_select is
                  		when "000"   => DATA_WDATA <= IN_DATA;
               			when "001"   => DATA_WDATA <= DATA_RDATA;
               			when "010"   => DATA_WDATA <= DATA_RDATA - 1;
               			when "011"   => DATA_WDATA <= DATA_RDATA + 1;
				when "100" =>
					if (storedInc > X"39") then
						DATA_WDATA <= (storedInc(3 downto 0) + "1001") & "0000";
					else
						DATA_WDATA <= storedInc(3 downto 0) & "0000";
					end if;

               			when others => DATA_WDATA <= (others => '0');
			end case;
		end process;
		
		-- ziskani momentalniho stavy >> sebereme dalsi

		GETSTATE: process (CLK, RESET)
		begin 
			if (RESET = '1') then
				pstate <= idle;
			elsif (rising_edge(CLK)) then
				pstate <= nstate;
			end if;	
		end process;

		READYSET: process (CLK, RESET)
		begin
			if (RESET = '1') then
				DONE <= '0';
				READY <= '0';
			elsif (readynow = '1') then
				READY <= '1';
			elsif (donenow = '1') then
				DONE <= '1';
			end if;
		end process;

		ATSIGNAL: process (CLK, RESET)
		begin
			if (RESET = '1') then
				atsymbolfound <= '0';
			elsif (rising_edge(CLK)) then
				if (atsymbolfoundset = '1') then
					atsymbolfound <= '1';
				elsif (atsymbolfoundreset = '1') then
					atsymbolfound <= '0';
				end if;
			end if;

		end process;

		STORETHETHING: process (CLK, RESET, storedInc)
		begin
			if (RESET = '1') then
				storedInc <= (others => '0');
			elsif (rising_edge(CLK)) then
				if (pstate = decode) then
					storedInc <= DATA_RDATA;
				end if;
			end if;
		end process;

		FSM: process (RESET, pstate, DATA_RDATA, EN, OUT_BUSY, IN_VLD, atsymbolfound)
		begin
		
          		DATA_EN   <= '0';
			OUT_INV <= '0';
          		DATA_RDWR <= '0';
          		IN_REQ    <= '0';
          		OUT_WE    <= '0';
          		OUT_DATA  <= X"00";
          		prc_inc    <= '0';
          		prc_dec    <= '0';
          		ptr_inc   <= '0';
          		ptr_dec   <= '0';
          		cnt_inc   <= '0';
          		cnt_dec   <= '0';
          		mx1_select   <= '0';
          		mx2_select   <= "000";
			atsymbolfoundset <= '0';
			atsymbolfoundreset <= '0';
			readynow <= '0';
			donenow <= '0';

			case pstate is
				when idle =>
					if (EN = '1' and atsymbolfound = '1') then
						nstate <= fetch;
						readynow <= '1';	
					elsif (EN = '1' and atsymbolfound = '0') then
						nstate <= startfetch;
					else	
						nstate <= idle;
					end if;

					-- cpu prepares to get a new instruction.
				when fetch =>
						nstate <= decode;
						mx1_select <= '0';
					       	DATA_RDWR <= '1';
						DATA_EN <= '1';

				when startfetch =>
						nstate <= decode;
						mx1_select <= '1';
						DATA_RDWR <= '1';
						DATA_EN <= '1';

					-- cpu decodes new instruction..
				when decode =>
					case DATA_RDATA is
						when X"40" => nstate <= programbounds;
						when X"2B" => nstate <= increment;
						when X"2D" => nstate <= decrement;	
						when X"3E" => nstate <= moveright;
						when X"3C" => nstate <= moveleft;
						when X"2E" => nstate <= print;
						when X"2C" => nstate <= input;
						when X"5B" => nstate <= forstart;
						when X"5D" => nstate <= forend;
						when X"28" => nstate <= dostart;
						when X"29" => nstate <= doend;
						when others => nstate <= nothing;
					end case;

					if ((DATA_RDATA >= X"30" and DATA_RDATA <= X"39") or
					(DATA_RDATA >= X"41" and DATA_RDATA < X"46")) then
						nstate <= storeHex;
					end if;

					if (atsymbolfound = '0' and DATA_RDATA = X"40") then
						atsymbolfoundset <= '1';
						ptr_inc <= '1';
						nstate <= idle;
					elsif (atsymbolfound = '0') then
						nstate <= startfetch;
						ptr_inc <= '1';
					end if;
					
				when nothing =>
					prc_inc <= '1';
					nstate <= fetch;

				when programbounds =>
					donenow <= '1';
					nstate <= idle;

				when moveright =>
					ptr_inc <= '1';
					prc_inc <= '1';
					nstate <= fetch;

				when moveleft =>
					ptr_dec <= '1';
					prc_inc <= '1';
					nstate <= fetch;

				when increment =>
					prc_inc <= '1';
					mx1_select <= '1';
					DATA_RDWR <= '1';
					DATA_EN <= '1';
					nstate <= increment2;

				when increment2 =>
					mx1_select <= '1';
					DATA_RDWR <= '0';
					DATA_EN <= '1';
					mx2_select <= "011";
					nstate <= fetch;

				when decrement =>
					prc_inc <= '1';
					mx1_select <= '1';
					DATA_RDWR <= '1';
					DATA_EN <= '1';
					nstate <= decrement2;

				when decrement2 =>
					mx1_select <= '1';
					DATA_RDWR <= '0';
					DATA_EN <= '1';
					mx2_select <= "010";
					nstate <= fetch;
				
				when print =>
					prc_inc <= '1';
					mx1_select <= '1';
					DATA_RDWR <= '1';
					DATA_EN <= '1';
					nstate <= print2;

				when print2 =>
					if (OUT_BUSY = '1') then
                         			nstate <= print2;
                    			else
						OUT_WE <= '1';
                         			OUT_DATA <= DATA_RDATA;
                         			nstate   <= fetch;
                    			end if;

				when input =>
					IN_REQ <= '1';
					if (IN_VLD = '1') then   
                    				nstate <= inputwaitdone;
					else
						nstate <= input;
					end if;

				when inputwaitdone =>
					prc_inc <= '1';
					mx1_select <= '1';
					mx2_select <= "000";
					DATA_RDWR <= '0';
					DATA_EN <= '1';
					nstate <= fetch;

				when forstart =>
					prc_inc    <= '1';
                    			mx1_select   <= '1';
                    			DATA_RDWR <= '1';
                    			DATA_EN   <= '1';
                    			nstate <= forcmp;
						-- nacteme data z bunky

				when forcmp =>
					if (DATA_RDATA = X"00") then
						mx1_select <= '0';
						DATA_RDWR <= '1';
						DATA_EN <= '1';
						nstate <= forskip;
					else
						nstate <= fetch;
					end if;

				when forskip =>
					prc_inc <= '1';
					if (DATA_RDATA = X"5D") then
						nstate <= fetch;	
					else
						nstate <= forcmp;
					end if;

				when forend =>
                    			mx1_select   <= '1';
                    			DATA_RDWR <= '1';
                    			DATA_EN   <= '1';
                    			nstate <= forcmpend;

				when forcmpend =>
					if (DATA_RDATA /= X"00") then
						mx1_select <= '0';
						DATA_RDWR <= '1';
						DATA_EN <= '1';
						nstate <= forendskip;
					else 
						prc_inc <= '1';
						nstate <= fetch;
					end if;

				when forendskip =>
					if (DATA_RDATA = X"5B") then
						prc_inc <= '1';
						nstate <= fetch;
					else
						prc_dec <= '1';
						nstate <= forcmpend;
					end if;

				when dostart =>
					prc_inc <= '1';
					nstate <= fetch;

				when doend =>
					mx1_select <= '1';
					DATA_RDWR <= '1';
					DATA_EN <= '1';
					nstate <= doendcmp;

				when doendcmp =>
					if (DATA_RDATA = X"00") then
						prc_inc <= '1';
						nstate <= fetch;
					else
						cnt_inc <= '1';
						prc_dec <= '1';
						mx1_select <= '0';
						DATA_RDWR <= '1';
						DATA_EN <= '1';
						nstate <= doendagain;
					end if;
				
				when doendagain =>

					mx1_select <= '0';
					DATA_RDWR <= '1';
					DATA_EN <= '1';
					nstate <= doendload;

					--if (DATA_RDATA = X"28") then
					--	prc_inc <= '1';
					--	nstate <= fetch;
					--else
					--	prc_dec <= '1';
					--	nstate <= doendload;
					--end if;

				when doendload =>
					mx1_select <= '0';
					DATA_RDWR <= '1';
					DATA_EN <= '1';
					
					if (DATA_RDATA = X"29") then
						cnt_inc <= '1';
						prc_dec <= '1';
						nstate <= doendagain;
					elsif (DATA_RDATA = X"28") then
						cnt_dec <= '1';

						if (cnt = X"0001") then
							prc_inc <= '1';
							nstate <= fetch;
						else
							prc_dec <= '1';
							nstate <= doendagain;
						end if;
					else
						prc_dec <= '1';
						nstate <= doendagain;
					end if;


					

				when storeHex =>
                    			prc_inc    <= '1';
                    			mx1_select <= '1';
                   			DATA_RDWR  <= '0';
                    			DATA_EN    <= '1';
                    			mx2_select <= "100";
                    			nstate     <= fetch;
				
				when others =>
					nstate <= idle;
				end case;
			end process;
		end behavioral;
	

 -- pri tvorbe kodu reflektujte rady ze cviceni INP, zejmena mejte na pameti, ze 
 --   - nelze z vice procesu ovladat stejny signal,
 --   - je vhodne mit jeden proces pro popis jedne hardwarove komponenty, protoze pak
 --      - u synchronnich komponent obsahuje sensitivity list pouze CLK a RESET a 
 --      - u kombinacnich komponent obsahuje sensitivity list vsechny ctene signaly. 
