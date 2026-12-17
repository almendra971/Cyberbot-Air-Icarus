classdef app1_final < matlab.apps.AppBase

    % Properties that correspond to app components
    properties (Access = public)
        UIFigure           matlab.ui.Figure
        PanelControl       matlab.ui.container.Panel
        PanelGrafica       matlab.ui.container.Panel
        UIAxes             matlab.ui.control.UIAxes
        UIAxesRpm          matlab.ui.control.UIAxes
        PlayButton         matlab.ui.control.Button
        GraficaButton      matlab.ui.control.Button
        PromTituloLabel    matlab.ui.control.Label
        VelPromLabel       matlab.ui.control.Label
        EkPromLabel        matlab.ui.control.Label
        RpmALabel          matlab.ui.control.Label
        RpmBLabel          matlab.ui.control.Label
        IndivButton        matlab.ui.control.StateButton
        SliderLabel        matlab.ui.control.Label
        Slider             matlab.ui.control.Slider
        SliderBLabel       matlab.ui.control.Label
        SliderB            matlab.ui.control.Slider
        UpButton           matlab.ui.control.Button
        LeftButton         matlab.ui.control.Button
        RightButton        matlab.ui.control.Button
        DownButton         matlab.ui.control.Button
        SolenoideButton    matlab.ui.control.Button   % 75 %
        Solenoide100Button matlab.ui.control.Button   % 100 %
        LogoUnivalle       matlab.ui.control.Image
        LogoIcarus         matlab.ui.control.Image
        TituloLabel        matlab.ui.control.Label
        EstadoRobotLabel   matlab.ui.control.Label
        EstadoConexLabel   matlab.ui.control.Label
        EkLabel            matlab.ui.control.Label
        DistLabel          matlab.ui.control.Label
        GolesButton        matlab.ui.control.Button
        FaltasButton       matlab.ui.control.Button
        ConteoLabel        matlab.ui.control.Label
        DisparoLabel       matlab.ui.control.Label
    end

    properties (Access = private)
        Activo logical = false
        EnGrafica logical = false
        Individual logical = false
        Udp                      % puerto UDP (se crea una sola vez)
        IP = "192.168.4.1"       % IP de la Pico W en modo AP
        Puerto = 5005
        VelMin = 25              % velocidad minima permitida (%)
        VelA = 50                % velocidad motor A (%)
        VelB = 50                % velocidad motor B (%)
        PulsoMs = 400            % duracion de un click en una flecha
        PulsoSolMs = 500         % duracion de un click en el solenoide
        UltimoLog = ''
        TimerMov
        TimerSol
        T0                       % instante en que se pulso Play
        MasaRobot = 0.77         % kg (el robot pesa 770 g)
        RadioRueda = 0.032       % m  (radio de la rueda, ~32 mm)
        HistRT = 0               % tiempos de las muestras del encoder (s)
        HistRA = 0               %   motor A (rpm, con signo)
        HistRB = 0               %   motor B (rpm, con signo)
        HistEk = 0               %   energia cinetica del robot (J)
        Recorrido = 0            % distancia total recorrida (m)
        UltRx                    % tic del ultimo dato recibido de la Pico
        UltPing                  % tic del ultimo aviso 'h' enviado
        PingsFallidos = 0        % avisos 'h' seguidos sin respuesta
        Goles = 0                % contador de goles de la corrida
        Faltas = 0               % contador de faltas de la corrida
        NDisp75 = 0              % disparos al 75 %
        NDisp100 = 0             % disparos al 100 %
        UltNivel = 0             % nivel de potencia del ultimo disparo (%)
        SolEnc logical = false   % solenoide encendido por teclado (1 disparo por pulsacion)
        PotSolW75 = 5.5          % W, potencia electrica ESTIMADA al 75 %  <-- ajusta con tu medicion
        PotSolW100 = 8           % W, potencia electrica ESTIMADA al 100 % <-- ajusta con tu medicion
        TimerEstado              % timer periodico del estado de conexion
        hEk
        hRA
        hRB
    end

    methods (Access = private)

        % Envia un mensaje UDP a la Pico
        function enviar(app, msg)
            try
                write(app.Udp, uint8(msg), "uint8", app.IP, app.Puerto);
            catch
                app.registrar('Sin conexion');
            end
        end

        % Recibe las rpm que manda la Pico: "r,rpmA,rpmB"
        function recibirDatos(app, src)
            try
                while src.NumDatagramsAvailable > 0
                    d = read(src, 1, "uint8");
                    partes = strsplit(strtrim(char(d(1).Data)), ',');
                    if numel(partes) == 3 && strcmp(partes{1}, 'r')
                        app.UltRx = tic;                 % hay comunicacion con la Pico
                        app.PingsFallidos = 0;
                        ra = str2double(partes{2});
                        rb = str2double(partes{3});
                        app.RpmALabel.Text = sprintf('Motor A: %4.0f rpm', ra);
                        app.RpmBLabel.Text = sprintf('Motor B: %4.0f rpm', rb);
                        if app.Activo
                            t = toc(app.T0);
                            % velocidad lineal del robot: promedio de las dos ruedas (m/s)
                            v = (ra + rb) / 2 * 2 * pi * app.RadioRueda / 60;
                            dt = t - app.HistRT(end);
                            app.Recorrido = app.Recorrido + abs(v) * dt;
                            ek = 0.5 * app.MasaRobot * v^2;     % Ek = 1/2 m v^2
                            app.HistRT(end+1) = t;
                            app.HistRA(end+1) = ra;
                            app.HistRB(end+1) = rb;
                            app.HistEk(end+1) = ek;
                            app.EkLabel.Text   = sprintf('Ek: %.4f J', ek);
                            app.DistLabel.Text = sprintf('Recorrido: %.2f m', app.Recorrido);
                            if app.EnGrafica
                                app.actualizarGrafica();     % grafica en tiempo real
                            end
                        end
                    elseif strcmp(partes{1}, 'c') && app.Activo
                        % eventos del celular: "c,g" gol, "c,f" falta, "c,s,75" disparo
                        if numel(partes) == 2 && strcmp(partes{2}, 'g')
                            app.Goles = app.Goles + 1;
                            app.GolesButton.Text = sprintf('Goles: %d', app.Goles);
                        elseif numel(partes) == 2 && strcmp(partes{2}, 'f')
                            app.Faltas = app.Faltas + 1;
                            app.FaltasButton.Text = sprintf('Faltas: %d', app.Faltas);
                        elseif numel(partes) == 3 && strcmp(partes{2}, 's')
                            app.registrarDisparo(str2double(partes{3}));
                        end
                    end
                end
            catch
            end
        end

        % El historial se quito de la interfaz. Se deja esta funcion vacia
        % para no tocar las demas llamadas; ya no muestra nada.
        function registrar(~, ~)
        end

        % Promedios de toda la corrida (Play -> Stop), ponderados en el tiempo.
        % v = (v1 + v2)/2 con vi = (dGiros/N)*(2*pi*r/dt)  (Ec. 9 y 10);
        % las rpm del encoder ya equivalen a dGiros/(N*dt)*60.
        function mostrarPromedios(app)
            t = app.HistRT;
            if numel(t) < 2 || t(end) - t(1) <= 0
                vProm = 0;
                ekProm = 0;
            else
                v = (app.HistRA + app.HistRB) / 2 * 2 * pi * app.RadioRueda / 60;   % m/s
                T = t(end) - t(1);
                vProm  = trapz(t, abs(v)) / T;
                ekProm = trapz(t, app.HistEk) / T;
            end
            app.VelPromLabel.Text = sprintf('Vel. promedio: %.3f m/s', vProm);
            app.EkPromLabel.Text  = sprintf('Ek promedio: %.4f J', ekProm);
            app.ConteoLabel.Text  = sprintf('Goles: %d  |  Faltas: %d', app.Goles, app.Faltas);
            app.PromTituloLabel.Visible = 'on';
            app.VelPromLabel.Visible = 'on';
            app.EkPromLabel.Visible = 'on';
            app.ConteoLabel.Visible = 'on';
        end

        % Anota un disparo: nivel de potencia usado (75 o 100 %)
        function registrarDisparo(app, pot)
            if pot >= 100
                app.NDisp100 = app.NDisp100 + 1;
            else
                app.NDisp75 = app.NDisp75 + 1;
            end
            app.UltNivel = pot;
            app.actualizarDisparos();
        end

        % Texto de disparos que se ve debajo de las graficas
        function actualizarDisparos(app)
            if app.UltNivel == 0
                app.DisparoLabel.Text = 'Disparos: 0';
                return
            end
            if app.UltNivel >= 100
                pw = app.PotSolW100;
            else
                pw = app.PotSolW75;
            end
            app.DisparoLabel.Text = sprintf( ...
                'Disparos: %d (75 %%: %d, 100 %%: %d)  |  Ultimo: %d %%  |  Pot. est.: %.1f W', ...
                app.NDisp75 + app.NDisp100, app.NDisp75, app.NDisp100, app.UltNivel, pw);
        end

        function ocultarPromedios(app)
            app.PromTituloLabel.Visible = 'off';
            app.VelPromLabel.Visible = 'off';
            app.EkPromLabel.Visible = 'off';
            app.ConteoLabel.Visible = 'off';
        end

        % Fija la velocidad de un motor respetando el minimo.
        % canal 'A' o 'B'. En modo general, el slider mueve los dos
        % motores juntos conservando la diferencia entre ellos.
        function setVel(app, canal, v)
            if strcmp(canal, 'B')
                app.VelB = max(app.VelMin, min(100, round(v)));
            elseif app.Individual
                app.VelA = max(app.VelMin, min(100, round(v)));
            else
                % Velocidad general: se conserva la diferencia entre motores
                dif = app.VelB - app.VelA;
                lo = app.VelMin - min(0, dif);   % minimo para que ambos sean >= VelMin
                hi = 100 - max(0, dif);          % maximo para que ambos sean <= 100
                v = max(lo, min(hi, round(v)));
                app.VelA = v;
                app.VelB = v + dif;
                app.SliderB.Value = app.VelB;    % mantiene el slider B sincronizado
            end
            app.actualizarEtiquetasVel();
        end

        function actualizarEtiquetasVel(app)
            if app.Individual
                app.SliderLabel.Text  = sprintf('A %d%%', app.VelA);
                app.SliderBLabel.Text = sprintf('B %d%%', app.VelB);
            elseif app.VelA == app.VelB
                app.SliderLabel.Text = sprintf('Vel %d%%', app.VelA);
            else
                app.SliderLabel.Text = sprintf('%d/%d%%', app.VelA, app.VelB);
            end
        end

        % Timer de un solo disparo: ejecuta fcn despues de ms milisegundos
        function t = nuevoTimer(app, tAnterior, fcn, ms)
            if ~isempty(tAnterior) && isvalid(tAnterior)
                stop(tAnterior);
                delete(tAnterior);
            end
            t = timer('StartDelay', ms/1000, 'TimerFcn', @(~,~) fcn());
            start(t);
        end

        function cancelarTimers(app)
            if ~isempty(app.TimerMov) && isvalid(app.TimerMov)
                stop(app.TimerMov); delete(app.TimerMov);
            end
            if ~isempty(app.TimerSol) && isvalid(app.TimerSol)
                stop(app.TimerSol); delete(app.TimerSol);
            end
        end

        % Estado del robot: encendido (Play) / apagado
        function actualizarEstadoRobot(app)
            if app.Activo
                app.EstadoRobotLabel.Text = 'Robot: ENCENDIDO';
                app.EstadoRobotLabel.FontColor = [0 0.55 0.2];
            else
                app.EstadoRobotLabel.Text = 'Robot: APAGADO';
                app.EstadoRobotLabel.FontColor = [0.8 0.1 0.1];
            end
        end

        % Estado de la comunicacion: conectado si llegaron datos de la Pico
        % en los ultimos 2 s. Si no, intenta avisarle a la Pico cada 2 s.
        function revisarConexion(app)
            if ~isvalid(app) || isempty(app.UIFigure) || ~isvalid(app.UIFigure)
                return
            end
            if ~isempty(app.UltRx) && toc(app.UltRx) < 2
                app.EstadoConexLabel.Text = 'Conexion: CONECTADO';
                app.EstadoConexLabel.FontColor = [0 0.55 0.2];
            else
                app.EstadoConexLabel.Text = 'Conexion: DESCONECTADO';
                app.EstadoConexLabel.FontColor = [0.8 0.1 0.1];
                % Maximo 3 avisos seguidos sin respuesta: evita llenar la consola
                % de advertencias si el PC no esta en la red de la Pico.
                if app.PingsFallidos < 3 && (isempty(app.UltPing) || toc(app.UltPing) > 2)
                    app.UltPing = tic;
                    app.PingsFallidos = app.PingsFallidos + 1;
                    try
                        write(app.Udp, uint8('h'), "uint8", app.IP, app.Puerto);
                    catch
                    end
                end
            end
        end

        % Envia un movimiento y lo anota
        function moverTecla(app, tecla)
            app.enviar(sprintf('%s,%d,%d', tecla, app.VelA, app.VelB));
            if app.Individual || app.VelA ~= app.VelB
                app.registrar(sprintf('%s %d/%d', upper(tecla), app.VelA, app.VelB));
            else
                app.registrar(sprintf('%s %d%%', upper(tecla), app.VelA));
            end
        end

        % Detiene los motores
        function pararMov(app, ~)
            app.enviar('x');
        end

        % Click en una flecha: avanza un pulso corto y se detiene solo
        function pulsoMovimiento(app, tecla)
            if ~app.Activo
                app.registrar('Pulsa Play');
                return
            end
            app.moverTecla(tecla);
            app.TimerMov = app.nuevoTimer(app.TimerMov, @() app.pararMov(false), app.PulsoMs);
            focus(app.UIFigure);
        end

        % Pulso corto de solenoide a una potencia dada (%)
        function pulsoSolenoide(app, pot)
            if ~app.Activo
                app.registrar('Pulsa Play');
                return
            end
            app.enviar(sprintf('e,%d', pot));
            app.registrarDisparo(pot);
            app.TimerSol = app.nuevoTimer(app.TimerSol, @() app.enviar('o'), app.PulsoSolMs);
            focus(app.UIFigure);
        end

        % Redibuja las dos graficas
        function actualizarGrafica(app)
            set(app.hEk, 'XData', app.HistRT, 'YData', app.HistEk);
            set(app.hRA, 'XData', app.HistRT, 'YData', app.HistRA);
            set(app.hRB, 'XData', app.HistRT, 'YData', app.HistRB);
            tmax = max(10, app.HistRT(end));
            xlim(app.UIAxes,    [0 tmax]);
            xlim(app.UIAxesRpm, [0 tmax]);
            ylim(app.UIAxes, [0 max(0.01, 1.2 * max(app.HistEk))]);
        end
    end

    % Callbacks that handle component events
    methods (Access = private)

        % Code that executes after component creation
        function startupFcn(app)
            app.Udp = udpport("datagram");
            configureCallback(app.Udp, "datagram", 1, @(src, ~) app.recibirDatos(src));
            app.T0 = tic;

            % Grafica superior: ENERGIA CINETICA del robot (J)
            ax = app.UIAxes;
            title(ax, 'Energia cinetica del robot');
            xlabel(ax, 'Tiempo (s)');
            ylabel(ax, 'Ek (J)');
            grid(ax, 'on'); hold(ax, 'on');
            ylim(ax, [0 0.01]);
            app.hEk = plot(ax, 0, 0, '-', 'Color', [0.47 0.67 0.19], 'LineWidth', 2);

            % Grafica inferior: velocidad MEDIDA con los encoders (rpm)
            ax2 = app.UIAxesRpm;
            title(ax2, 'Velocidad medida (encoder)');
            xlabel(ax2, 'Tiempo (s)');
            ylabel(ax2, 'rpm');
            grid(ax2, 'on'); hold(ax2, 'on');
            ylim(ax2, [-320 320]);
            app.hRA = plot(ax2, 0, 0, '-',  'Color', [0 0.45 0.74], 'LineWidth', 2);
            app.hRB = plot(ax2, 0, 0, '--', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.5);
            legend(ax2, [app.hRA app.hRB], {'Motor A', 'Motor B'}, 'Location', 'northeast');

            app.actualizarEtiquetasVel();
            app.actualizarEstadoRobot();
            app.registrar('Pulsa Play');

            % Revisa la conexion con la Pico cada 0.5 s
            app.TimerEstado = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.5, ...
                'TimerFcn', @(~,~) app.revisarConexion());
            start(app.TimerEstado);
        end

        % Play / Stop
        function PlayButtonPushed(app, event)
            app.Activo = ~app.Activo;
            if app.Activo
                % nueva sesion: se reinician los historiales
                app.HistRT = 0; app.HistRA = 0; app.HistRB = 0; app.HistEk = 0;
                app.Recorrido = 0;
                app.Goles = 0; app.Faltas = 0;
                app.GolesButton.Text = 'Goles: 0';
                app.FaltasButton.Text = 'Faltas: 0';
                app.NDisp75 = 0; app.NDisp100 = 0; app.UltNivel = 0; app.SolEnc = false;
                app.actualizarDisparos();
                app.EkLabel.Text = 'Ek: 0.0000 J';
                app.DistLabel.Text = 'Recorrido: 0.00 m';
                app.T0 = tic;
                app.PlayButton.Text = 'Stop';
                app.ocultarPromedios();
                app.actualizarEstadoRobot();
                app.registrar('Play: ON');
                app.PingsFallidos = 0;
                app.enviar('h');    % la Pico aprende la direccion de MATLAB y empieza a mandar las rpm
                focus(app.UIFigure);
            else
                app.PlayButton.Text = 'Play';
                app.cancelarTimers();
                app.pararMov(true);
                app.actualizarGrafica();
                app.mostrarPromedios();
                app.actualizarEstadoRobot();
                app.registrar('Play: OFF');
            end
        end

        % Grafica <-> Control (solo visible con Play apagado)
        function GraficaButtonPushed(app, event)
            app.EnGrafica = ~app.EnGrafica;
            if app.EnGrafica
                app.actualizarGrafica();
                app.PanelControl.Visible = 'off';
                app.PanelGrafica.Visible = 'on';
                app.GraficaButton.Text = 'Control';
            else
                app.PanelGrafica.Visible = 'off';
                app.PanelControl.Visible = 'on';
                app.GraficaButton.Text = 'Grafica';
                focus(app.UIFigure);
            end
        end

        % Flechas (click o toque)
        function UpButtonPushed(app, event)
            app.pulsoMovimiento('s');
        end

        function LeftButtonPushed(app, event)
            app.pulsoMovimiento('d');
        end

        function RightButtonPushed(app, event)
            app.pulsoMovimiento('a');
        end

        function DownButtonPushed(app, event)
            app.pulsoMovimiento('w');
        end

        % Botones del solenoide: negro 75 %, rojo 100 %
        function SolenoideButtonPushed(app, event)
            app.pulsoSolenoide(75);
        end

        function Solenoide100ButtonPushed(app, event)
            app.pulsoSolenoide(100);
        end

        % Contadores de goles y faltas (solo cuentan con Play encendido)
        function GolesButtonPushed(app, event)
            if ~app.Activo
                return
            end
            app.Goles = app.Goles + 1;
            app.GolesButton.Text = sprintf('Goles: %d', app.Goles);
            focus(app.UIFigure);
        end

        function FaltasButtonPushed(app, event)
            if ~app.Activo
                return
            end
            app.Faltas = app.Faltas + 1;
            app.FaltasButton.Text = sprintf('Faltas: %d', app.Faltas);
            focus(app.UIFigure);
        end

        % Boton Individual: una velocidad por motor
        function IndivButtonValueChanged(app, event)
            app.Individual = app.IndivButton.Value;
            app.SliderB.Value = app.VelB;
            if app.Individual
                app.SliderB.Visible = 'on';
                app.SliderBLabel.Visible = 'on';
                app.registrar('Individual');
            else
                app.SliderB.Visible = 'off';
                app.SliderBLabel.Visible = 'off';
                app.registrar('Vel general');
            end
            app.actualizarEtiquetasVel();
            focus(app.UIFigure);
        end

        % Slider A (o velocidad general) mientras se arrastra (mouse o dedo)
        function SliderValueChanging(app, event)
            app.setVel('A', event.Value);
        end

        % Slider A al soltar
        function SliderValueChanged(app, event)
            app.setVel('A', app.Slider.Value);
            app.Slider.Value = app.VelA;
            if app.Individual
                app.registrar(sprintf('A %d%%', app.VelA));
            else
                app.registrar(sprintf('Vel %d/%d%%', app.VelA, app.VelB));
            end
            focus(app.UIFigure);
        end

        % Slider B (solo en modo individual)
        function SliderBValueChanging(app, event)
            app.setVel('B', event.Value);
        end

        function SliderBValueChanged(app, event)
            app.setVel('B', app.SliderB.Value);
            app.SliderB.Value = app.VelB;
            app.registrar(sprintf('B %d%%', app.VelB));
            focus(app.UIFigure);
        end

        % Teclado: W A S D mueven, E = solenoide 100 %, Q = solenoide 75 %
        function UIFigureWindowKeyPress(app, event)
            if ~app.Activo
                return
            end
            tecla = lower(event.Key);
            if ismember(tecla, {'w','a','s','d'})
                app.moverTecla(tecla);
            elseif strcmp(tecla, 'e')
                app.enviar('e,100');
                if ~app.SolEnc          % una pulsacion mantenida cuenta como un solo disparo
                    app.SolEnc = true;
                    app.registrarDisparo(100);
                end
            elseif strcmp(tecla, 'q')
                app.enviar('e,75');
                if ~app.SolEnc
                    app.SolEnc = true;
                    app.registrarDisparo(75);
                end
            end
        end

        function UIFigureWindowKeyRelease(app, event)
            if ~app.Activo
                return
            end
            tecla = lower(event.Key);
            if ismember(tecla, {'w','a','s','d'})
                app.pararMov(false);      % soltar tecla = detener motores
                app.UltimoLog = '';
            elseif ismember(tecla, {'e','q'})
                app.enviar('o');          % soltar E o Q = apagar solenoide
                app.SolEnc = false;
                app.registrar('Sol OFF');
                app.UltimoLog = '';
            end
        end
    end

    % Component initialization
    methods (Access = private)

        % Create UIFigure and components
        function createComponents(app)

            app.UIFigure = uifigure('Visible', 'off');
            app.UIFigure.Position = [100 100 640 600];   % 120 px extra para el encabezado
            app.UIFigure.Color = [1 1 1];                % fondo completamente blanco
            app.UIFigure.Name = 'MATLAB App';
            app.UIFigure.WindowKeyPressFcn = createCallbackFcn(app, @UIFigureWindowKeyPress, true);
            app.UIFigure.WindowKeyReleaseFcn = createCallbackFcn(app, @UIFigureWindowKeyRelease, true);

            % ---------- Zona de controles ----------
            app.PanelControl = uipanel(app.UIFigure);
            app.PanelControl.BorderType = 'none';
            app.PanelControl.BackgroundColor = app.UIFigure.Color;
            app.PanelControl.Position = [0 0 640 480];

            app.PlayButton = uibutton(app.PanelControl, 'push');
            app.PlayButton.ButtonPushedFcn = createCallbackFcn(app, @PlayButtonPushed, true);
            app.PlayButton.Position = [50 384 97 31];
            app.PlayButton.Text = 'Play';

            % Promedios de la corrida: aparecen al pulsar Stop, se ocultan con Play
            app.PromTituloLabel = uilabel(app.PanelControl);
            app.PromTituloLabel.FontWeight = 'bold';
            app.PromTituloLabel.Position = [392 394 230 22];
            app.PromTituloLabel.Text = 'Promedios (Play a Stop)';
            app.PromTituloLabel.Visible = 'off';

            app.VelPromLabel = uilabel(app.PanelControl);
            app.VelPromLabel.Position = [392 366 230 22];
            app.VelPromLabel.Text = 'Vel. promedio: -- m/s';
            app.VelPromLabel.Visible = 'off';

            app.EkPromLabel = uilabel(app.PanelControl);
            app.EkPromLabel.Position = [392 338 230 22];
            app.EkPromLabel.Text = 'Ek promedio: -- J';
            app.EkPromLabel.Visible = 'off';

            % rpm medidas (zona libre a la izquierda)
            app.RpmALabel = uilabel(app.PanelControl);
            app.RpmALabel.Position = [50 330 200 22];
            app.RpmALabel.Text = 'Motor A: -- rpm';

            app.RpmBLabel = uilabel(app.PanelControl);
            app.RpmBLabel.Position = [50 305 200 22];
            app.RpmBLabel.Text = 'Motor B: -- rpm';

            % Energia cinetica instantanea y recorrido total
            app.EkLabel = uilabel(app.PanelControl);
            app.EkLabel.Position = [50 270 250 22];
            app.EkLabel.Text = 'Ek: 0.0000 J';

            app.DistLabel = uilabel(app.PanelControl);
            app.DistLabel.Position = [50 245 250 22];
            app.DistLabel.Text = 'Recorrido: 0.00 m';

            % Modo individual (una velocidad por motor)
            app.IndivButton = uibutton(app.PanelControl, 'state');
            app.IndivButton.ValueChangedFcn = createCallbackFcn(app, @IndivButtonValueChanged, true);
            app.IndivButton.Text = 'Individual';
            app.IndivButton.Position = [418 270 103 26];

            % Slider A (o velocidad general), minimo 25 %
            app.SliderLabel = uilabel(app.PanelControl);
            app.SliderLabel.HorizontalAlignment = 'right';
            app.SliderLabel.Position = [327 225 80 22];
            app.SliderLabel.Text = 'Vel 50%';

            app.Slider = uislider(app.PanelControl);
            app.Slider.Limits = [25 100];
            app.Slider.MajorTicks = [25 50 75 100];
            app.Slider.MinorTicks = 25:5:100;
            app.Slider.Value = 50;
            app.Slider.ValueChangedFcn = createCallbackFcn(app, @SliderValueChanged, true);
            app.Slider.ValueChangingFcn = createCallbackFcn(app, @SliderValueChanging, true);
            app.Slider.Position = [418 236 185 3];

            % Slider B (solo visible en modo individual)
            app.SliderBLabel = uilabel(app.PanelControl);
            app.SliderBLabel.HorizontalAlignment = 'right';
            app.SliderBLabel.Position = [345 174 62 22];
            app.SliderBLabel.Text = 'B 50%';
            app.SliderBLabel.Visible = 'off';

            app.SliderB = uislider(app.PanelControl);
            app.SliderB.Limits = [25 100];
            app.SliderB.MajorTicks = [25 50 75 100];
            app.SliderB.MinorTicks = 25:5:100;
            app.SliderB.Value = 50;
            app.SliderB.ValueChangedFcn = createCallbackFcn(app, @SliderBValueChanged, true);
            app.SliderB.ValueChangingFcn = createCallbackFcn(app, @SliderBValueChanging, true);
            app.SliderB.Position = [418 185 185 3];
            app.SliderB.Visible = 'off';

            % Flechas
            app.UpButton = uibutton(app.PanelControl, 'push');
            app.UpButton.ButtonPushedFcn = createCallbackFcn(app, @UpButtonPushed, true);
            app.UpButton.FontSize = 18;
            app.UpButton.Position = [113 187 103 38];
            app.UpButton.Text = char(9650);      % triangulo arriba

            app.LeftButton = uibutton(app.PanelControl, 'push');
            app.LeftButton.ButtonPushedFcn = createCallbackFcn(app, @LeftButtonPushed, true);
            app.LeftButton.FontSize = 18;
            app.LeftButton.Position = [19 138 103 38];
            app.LeftButton.Text = char(9664);    % triangulo izquierda

            app.RightButton = uibutton(app.PanelControl, 'push');
            app.RightButton.ButtonPushedFcn = createCallbackFcn(app, @RightButtonPushed, true);
            app.RightButton.FontSize = 18;
            app.RightButton.Position = [215 138 103 38];
            app.RightButton.Text = char(9654);   % triangulo derecha

            app.DownButton = uibutton(app.PanelControl, 'push');
            app.DownButton.ButtonPushedFcn = createCallbackFcn(app, @DownButtonPushed, true);
            app.DownButton.FontSize = 18;
            app.DownButton.Position = [113 79 103 38];
            app.DownButton.Text = char(9660);    % triangulo abajo

            % Solenoide: negro 75 %, rojo 100 %
            app.SolenoideButton = uibutton(app.PanelControl, 'push');
            app.SolenoideButton.ButtonPushedFcn = createCallbackFcn(app, @SolenoideButtonPushed, true);
            app.SolenoideButton.FontSize = 18;
            app.SolenoideButton.Position = [397 99 103 38];
            app.SolenoideButton.Text = char(11035);              % cuadrado negro (75 %)

            app.Solenoide100Button = uibutton(app.PanelControl, 'push');
            app.Solenoide100Button.ButtonPushedFcn = createCallbackFcn(app, @Solenoide100ButtonPushed, true);
            app.Solenoide100Button.FontSize = 18;
            app.Solenoide100Button.Position = [510 99 103 38];
            app.Solenoide100Button.Text = char([55357 57317]);   % cuadrado rojo (100 %), emoji U+1F7E5

            % Contadores pequenos de goles y faltas
            app.GolesButton = uibutton(app.PanelControl, 'push');
            app.GolesButton.ButtonPushedFcn = createCallbackFcn(app, @GolesButtonPushed, true);
            app.GolesButton.FontSize = 13;
            app.GolesButton.Position = [397 20 103 30];
            app.GolesButton.Text = 'Goles: 0';
            app.GolesButton.BackgroundColor = [0.20 0.65 0.30];
            app.GolesButton.FontColor = [1 1 1];

            app.FaltasButton = uibutton(app.PanelControl, 'push');
            app.FaltasButton.ButtonPushedFcn = createCallbackFcn(app, @FaltasButtonPushed, true);
            app.FaltasButton.FontSize = 13;
            app.FaltasButton.Position = [510 20 103 30];
            app.FaltasButton.Text = 'Faltas: 0';
            app.FaltasButton.BackgroundColor = [0.95 0.75 0.10];

            % Conteo final: aparece al pulsar Stop, se oculta con Play
            app.ConteoLabel = uilabel(app.PanelControl);
            app.ConteoLabel.Position = [392 310 230 22];
            app.ConteoLabel.Text = 'Goles: 0  |  Faltas: 0';
            app.ConteoLabel.Visible = 'off';

            % ---------- Zona de graficas ----------
            app.PanelGrafica = uipanel(app.UIFigure);
            app.PanelGrafica.BorderType = 'none';
            app.PanelGrafica.BackgroundColor = app.UIFigure.Color;
            app.PanelGrafica.Position = [0 0 640 480];
            app.PanelGrafica.Visible = 'off';

            app.UIAxes = uiaxes(app.PanelGrafica);
            app.UIAxes.Position = [20 225 600 150];

            app.UIAxesRpm = uiaxes(app.PanelGrafica);
            app.UIAxesRpm.Position = [20 40 600 175];

            % Disparos y potencia, debajo de las graficas
            app.DisparoLabel = uilabel(app.PanelGrafica);
            app.DisparoLabel.HorizontalAlignment = 'center';
            app.DisparoLabel.Position = [20 8 600 24];
            app.DisparoLabel.Text = 'Disparos: 0';

            % ---------- Boton Grafica / Control (encima de ambas zonas) ----------
            app.GraficaButton = uibutton(app.UIFigure, 'push');
            app.GraficaButton.ButtonPushedFcn = createCallbackFcn(app, @GraficaButtonPushed, true);
            app.GraficaButton.Position = [215 384 98 31];
            app.GraficaButton.Text = 'Grafica';

            % ---------- Logos (franja superior) ----------
            % Guarda univalle.png e icarus.png en la misma carpeta que este .m
            app.LogoUnivalle = uiimage(app.UIFigure);
            app.LogoUnivalle.ImageSource = 'univalle.png';
            app.LogoUnivalle.ScaleMethod = 'fit';
            app.LogoUnivalle.Position = [15 485 95 110];

            app.TituloLabel = uilabel(app.UIFigure);
            app.TituloLabel.Text = 'CYBERBOT';
            app.TituloLabel.HorizontalAlignment = 'center';
            app.TituloLabel.VerticalAlignment = 'center';
            app.TituloLabel.FontName = 'Times New Roman';
            app.TituloLabel.FontSize = 28;
            app.TituloLabel.FontColor = [0.85 0.33 0.04];   % naranja
            app.TituloLabel.Position = [170 520 300 40];

            app.LogoIcarus = uiimage(app.UIFigure);
            app.LogoIcarus.ImageSource = 'icarus.png';
            app.LogoIcarus.ScaleMethod = 'fit';
            app.LogoIcarus.Position = [500 485 130 110];

            % ---------- Estado del robot y de la conexion (siempre visibles) ----------
            app.EstadoRobotLabel = uilabel(app.UIFigure);
            app.EstadoRobotLabel.HorizontalAlignment = 'center';
            app.EstadoRobotLabel.FontWeight = 'bold';
            app.EstadoRobotLabel.Position = [125 490 170 22];
            app.EstadoRobotLabel.Text = 'Robot: APAGADO';

            app.EstadoConexLabel = uilabel(app.UIFigure);
            app.EstadoConexLabel.HorizontalAlignment = 'center';
            app.EstadoConexLabel.FontWeight = 'bold';
            app.EstadoConexLabel.Position = [300 490 190 22];
            app.EstadoConexLabel.Text = 'Conexion: DESCONECTADO';

            app.UIFigure.Visible = 'on';
        end
    end

    % App creation and deletion
    methods (Access = public)

        % Construct app
        function app = app1_final

            createComponents(app)
            registerApp(app, app.UIFigure)
            runStartupFcn(app, @startupFcn)

            if nargout == 0
                clear app
            end
        end

        % Code that executes before app deletion
        function delete(app)

            try
                configureCallback(app.Udp, "off");
            catch
            end
            app.cancelarTimers();
            try
                if ~isempty(app.TimerEstado) && isvalid(app.TimerEstado)
                    stop(app.TimerEstado); delete(app.TimerEstado);
                end
            catch
            end
            try
                app.enviar('x');
            catch
            end
            app.Udp = [];
            delete(app.UIFigure)
        end
    end
end    
