function plot_payload_study(benchmarkRoot, runFolder)
%PLOT_PAYLOAD_STUDY Plot the actuator model and one recorded payload decision.
% Pass the path to invisible-payload-matlab and its V2 results folder.
output = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'drone-payload');
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(fullfile(benchmarkRoot, 'src'));
manifest = jsondecode(fileread(fullfile(runFolder, 'manifest.json')));
assert(strcmp(manifest.mode, 'v2'), 'Use a V2 development comparison.');
params = manifest.parameters.candidate;
period = manifest.configuration.dataset.sample_period_s;
flights = payload.loadShard(fullfile(benchmarkRoot, 'data', 'raw', 'val_00086.mat'), period);
flight = flights([flights.id] == "val_00086:1");
assert(isscalar(flight) && flight.eventType == "pickup", 'The example pickup must be present.');
[alerts, trace] = payload.replayStep(payload.flightTelemetry(flight), params);
matchWindow = manifest.configuration.evaluation.match_window_s;
matches = alerts.Type == "pickup" & alerts.Time >= flight.eventTime & ...
    alerts.Time <= flight.eventTime + matchWindow;
alertTime = min(alerts.Time(matches));
assert(isscalar(alertTime), 'Replay must detect the recorded pickup.');

motorPlot(fullfile(output, 'motor-step.png'), period, params.motorTimeConstant);
pickupPlot(fullfile(output, 'pickup-decision.png'), trace, flight.eventTime, alertTime, params);
end

function motorPlot(file, period, tau)
ink = [0.12 0.15 0.16];
green = [0.05 0.39 0.30];
copper = [0.65 0.27 0.16];
[fig, ax] = plotFrame(ink);
closeFigure = onCleanup(@() close(fig));
stopTime = 6*period;
time = linspace(0, stopTime, 241);
response = 1-exp(-time/tau);
sampleTimes = (0:6)*period;
pole = exp(-period/tau);
samples = filter(1-pole, [1 -pole], [0 ones(1,6)]);
assert(max(abs(samples-(1-exp(-sampleTimes/tau)))) < 1e-12, ...
    'The sampled response must match the continuous model at the sample times.');

command = stairs(ax, 1000*[-period/2 0 stopTime], [0 1 1], '--', ...
    'Color', [0.39 0.42 0.44], 'LineWidth', 1.4);
thrust = plot(ax, 1000*[-period/2 time], [0 response], '-', ...
    'Color', green, 'LineWidth', 2.2);
markers = plot(ax, 1000*sampleTimes, samples, 'o', 'Color', copper, ...
    'MarkerFaceColor', copper, 'MarkerSize', 5);
plot(ax, [0 1000*tau 1000*tau], [1-exp(-1) 1-exp(-1) 0], ':', ...
    'Color', [0.47 0.5 0.49], 'LineWidth', 1);
xlabel(ax, 'Time (ms)', 'Color', ink);
ylabel(ax, 'Normalized command and thrust', 'Color', ink);
xlim(ax, 1000*[-period/2 stopTime]);
ylim(ax, [-0.05 1.12]);
xticks(ax, 1000*sampleTimes);
yticks(ax, 0:0.25:1);
addLegend(ax, [command thrust markers], {'Motor command', 'Thrust model', 'Samples'}, ink);
printFigure(fig, file);
end

function pickupPlot(file, trace, eventTime, alertTime, params)
ink = [0.12 0.15 0.16];
green = [0.05 0.39 0.30];
copper = [0.65 0.27 0.16];
[fig, ax] = plotFrame(ink);
closeFigure = onCleanup(@() close(fig));
alertIndex = find(abs(trace.Time-alertTime) < 1e-8);
confirmation = alertIndex-params.confirmationSamples+1:alertIndex;
reference = confirmation(1)-params.referenceSamples:confirmation(1)-1;
signal = trace.NormalizedAcceleration;
limit = mean(signal(reference)) - params.threshold(1);
assert(all(signal(confirmation) <= limit), 'Both confirmation samples must clear the pickup threshold.');
time = 1000*(trace.Time-eventTime);
window = [-260 220];

line(ax, window, [limit limit], 'LineStyle', '--', 'Color', [0.39 0.42 0.44], 'LineWidth', 1.2);
line(ax, [0 0], [9.5 12.6], 'LineStyle', ':', 'Color', [0.53 0.55 0.54], 'LineWidth', 1);
plot(ax, time, signal, '-o', 'Color', [0.43 0.49 0.49], 'LineWidth', 1.5, ...
    'MarkerSize', 3, 'MarkerFaceColor', [0.43 0.49 0.49]);
refDots = plot(ax, time(reference), signal(reference), 's', 'Color', copper, ...
    'MarkerFaceColor', copper, 'MarkerSize', 7);
confirmDots = plot(ax, time(confirmation), signal(confirmation), 'o', ...
    'Color', green, 'MarkerFaceColor', green, 'MarkerSize', 7);
plot(ax, time(alertIndex), signal(alertIndex), 'o', 'Color', green, ...
    'MarkerSize', 11, 'LineWidth', 1.3);
limitKey = plot(ax, NaN, NaN, '--', 'Color', [0.39 0.42 0.44], 'LineWidth', 1.2);
xlabel(ax, 'Time from labeled pickup (ms)', 'Color', ink);
ylabel(ax, 'Normalized acceleration (m/s²)', 'Color', ink);
xlim(ax, window);
ylim(ax, [9.5 12.6]);
xticks(ax, -200:100:200);
yticks(ax, 10:12);
addLegend(ax, [refDots confirmDots limitKey], {'Reference', 'Confirmation', 'Pickup threshold'}, ink);
printFigure(fig, file);
fprintf('Verified pickup at %.3f s, alert at %.3f s, threshold %.2f m/s².\n', ...
    eventTime, alertTime, limit);
end

function [fig, ax] = plotFrame(ink)
fig = figure('Visible', 'off', 'Color', 'white', 'Position', [20 20 720 365], ...
    'DefaultAxesFontName', 'Arial', 'DefaultTextFontName', 'Arial');
ax = axes(fig, 'Position', [0.15 0.19 0.81 0.62], 'Color', 'white', ...
    'XColor', ink, 'YColor', ink, 'FontSize', 14, 'Box', 'off', 'TickLength', [0 0], ...
    'GridColor', ink, 'GridAlpha', 0.15, 'YGrid', 'on');
hold(ax, 'on');
end

function addLegend(ax, handles, labels, ink)
key = legend(ax, handles, labels, 'Orientation', 'horizontal', ...
    'Location', 'northoutside', 'Box', 'off', 'TextColor', ink, 'FontSize', 13);
key.Units = 'normalized';
key.Position(1:2) = [0.145 0.88];
end

function printFigure(fig, file)
fig.PaperPositionMode = 'auto';
print(fig, file, '-dpng', '-r144');
end
