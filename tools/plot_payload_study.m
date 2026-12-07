function plot_payload_study(benchmarkRoot, runFolder)
%PLOT_PAYLOAD_STUDY Render the portfolio figures from a verified MATLAB run.
% Pass the path to invisible-payload-matlab and its V2 results folder.
output = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'drone-payload');
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(fullfile(benchmarkRoot, 'src'));
manifest = jsondecode(fileread(fullfile(runFolder, 'manifest.json')));
assert(strcmp(manifest.mode, 'v2'), 'Use a V2 development comparison.');
metrics = readtable(fullfile(runFolder, 'metrics.csv'), 'TextType', 'string');
flights = payload.loadShard(fullfile(benchmarkRoot, 'data', 'raw', 'val_00086.mat'), ...
    manifest.configuration.dataset.sample_period_s);

pickup = replayCase(flights([flights.id] == "val_00086:1"), manifest.parameters);
maneuver = replayCase(flights([flights.id] == "val_00086:7"), manifest.parameters);
pickup.center = pickup.eventTime;
maneuver.center = 6.95;
inWindow = pickup.v2Alerts.Type == "pickup" & pickup.v2Alerts.Time >= pickup.center & ...
    pickup.v2Alerts.Time <= pickup.center + manifest.configuration.evaluation.match_window_s;
pickup.confirmedAt = min(pickup.v2Alerts.Time(inWindow));
assert(isscalar(pickup.confirmedAt) && maneuver.eventType == "none" && ...
    any(abs(maneuver.v1Alerts.Time-maneuver.center) < 1e-8 & maneuver.v1Alerts.Type == "pickup") && ...
    isempty(maneuver.v2Alerts), 'Replay did not reproduce the selected examples.');

accelerationPlot(fullfile(output, 'flight-acceleration.png'), pickup, maneuver);
scorePlot(fullfile(output, 'pickup-scores.png'), pickup, true);
scorePlot(fullfile(output, 'maneuver-scores.png'), maneuver, false);
totalsPlot(fullfile(output, 'alert-counts.png'), metrics);
fprintf('Pickup %.3f s, V2 alert %.3f s, delay %.1f ms. Maneuver false alert %.2f s.\n', ...
    pickup.center, pickup.confirmedAt, 1000*(pickup.confirmedAt-pickup.center), maneuver.center);
end

function result = replayCase(flight, params)
telemetry = payload.flightTelemetry(flight);
[result.v1Alerts, v1] = payload.replay(telemetry, params.v1_residual);
[result.v2Alerts, v2] = payload.replayStep(telemetry, params.candidate);
result.time = v1.Time;
result.acceleration = v1.Acceleration;
result.v1Score = v1.Score / params.v1_residual.threshold;
threshold = params.candidate.threshold;
scale = repmat(threshold(end), size(v2.Score));
scale(v2.Score < 0) = threshold(1);
result.v2Score = v2.Score ./ scale;
result.eventTime = flight.eventTime;
result.eventType = flight.eventType;
end

function accelerationPlot(file, pickup, maneuver)
paper = [0.105 0.115 0.125];
ink = [0.92 0.91 0.88];
mint = [0.48 0.85 0.72];
copper = [1.00 0.63 0.51];
[fig, ax] = plotFrame([680 340], paper, ink, [0.12 0.22 0.84 0.58]);
closeFigure = onCleanup(@() close(fig));
xlim(ax, [-300 400]);
ylim(ax, [-2.65 1.2]);
xticks(ax, -200:200:400);
yticks(ax, -2:1:1);
xline(ax, 0, ':', 'Color', ink, 'LineWidth', 1);
one = plot(ax, 1000*(pickup.time-pickup.center), pickup.acceleration, '-o', ...
    'Color', mint, 'MarkerSize', 3.5, 'MarkerFaceColor', mint, 'LineWidth', 2);
two = plot(ax, 1000*(maneuver.time-maneuver.center), maneuver.acceleration, '-s', ...
    'Color', copper, 'MarkerSize', 3.5, 'MarkerFaceColor', copper, 'LineWidth', 2);
text(ax, -300, 1.53, 'Vertical acceleration (m/s²)', 'Color', ink, ...
    'FontSize', 16, 'FontWeight', 'bold', 'Clipping', 'off');
xlabel(ax, 'Time from pickup or false alert (ms)', 'Color', ink, 'FontSize', 13);
key = legend(ax, [one, two], {'Payload pickup', 'Maneuver only'}, ...
    'Orientation', 'horizontal', 'Location', 'southoutside', 'Box', 'off', ...
    'TextColor', ink, 'FontSize', 12);
key.Units = 'normalized';
key.Position(1:2) = [0.115 0.012];
printFigure(fig, file);
end

function scorePlot(file, example, hasPickup)
paper = [1 1 1];
ink = [0.12 0.15 0.16];
green = [0.05 0.39 0.30];
copper = [0.65 0.27 0.16];
[fig, ax] = plotFrame([600 370], paper, ink, [0.13 0.16 0.83 0.64]);
closeFigure = onCleanup(@() close(fig));
window = [-270 330];
xlim(ax, window);
ylim(ax, [-2.65 1.45]);
xticks(ax, -200:100:300);
yticks(ax, [-2 -1 0 1]);
patch(ax, window([1 2 2 1]), [-1 -1 1 1], [0.94 0.96 0.95], 'EdgeColor', 'none');
boundary = [0.48 0.52 0.51];
yline(ax, [-1 1], '--', 'Color', boundary, 'LineWidth', 1);
xline(ax, 0, ':', 'Color', boundary, 'LineWidth', 1);
relativeTime = 1000*(example.time - example.center);
plot(ax, relativeTime, example.v1Score, '-s', 'Color', copper, ...
    'LineWidth', 2, 'MarkerSize', 4, 'MarkerFaceColor', copper);
plot(ax, relativeTime, example.v2Score, '-o', 'Color', green, ...
    'LineWidth', 2.2, 'MarkerSize', 4, 'MarkerFaceColor', green);

if hasPickup
    alertX = 1000*(example.confirmedAt-example.center);
    atAlert = abs(example.time-example.confirmedAt) < 1e-8;
    markAlert(ax, alertX, example.v2Score(atAlert), green);
    label = sprintf('V2 confirms at +%.0f ms', alertX);
    text(ax, 0, 1.18, 'Pickup', 'HorizontalAlignment', 'center', ...
        'FontSize', 13, 'FontWeight', 'bold', 'Color', ink);
else
    atAlert = abs(example.time-example.center) < 1e-8;
    markAlert(ax, 0, example.v1Score(atAlert), copper);
    label = 'V1 false alert · V2 stays quiet';
end
text(ax, window(1), 1.76, label, 'FontSize', 17, ...
    'FontWeight', 'bold', 'Color', ink, 'Clipping', 'off');
ylabel(ax, 'Score / threshold', 'Color', ink, 'FontSize', 13);
xlabel(ax, 'Time (ms)', 'Color', ink, 'FontSize', 13);
printFigure(fig, file);
end

function markAlert(ax, x, y, color)
plot(ax, x, y, 'o', 'MarkerSize', 11, 'LineWidth', 2, ...
    'MarkerFaceColor', color, 'MarkerEdgeColor', 'white');
end

function totalsPlot(file, metrics)
paper = [1 1 1];
ink = [0.12 0.15 0.16];
green = [0.05 0.39 0.30];
copper = [0.65 0.27 0.16];
rows = metrics(metrics.Group == "overall", :);
v1 = rows(rows.Detector == "v1 residual", :);
v2 = rows(rows.Detector == "v2", :);
assert(height(v1) == 1 && height(v2) == 1 && v1.Flights == v2.Flights);
[fig, ax] = plotFrame([780 330], paper, ink, [0.15 0.2 0.79 0.59]);
closeFigure = onCleanup(@() close(fig));
counts = [v2.Matched, v2.FalseAlerts; v1.Matched, v1.FalseAlerts];
bars = barh(ax, [1 2], counts, 0.62, 'stacked', 'EdgeColor', 'none');
bars(1).FaceColor = green;
bars(2).FaceColor = copper;
ax.XGrid = 'on';
ax.YGrid = 'off';
ax.Layer = 'bottom';
ax.YTick = [1 2];
ax.YTickLabel = {'V2', 'V1'};
xlim(ax, [0 ceil(max(sum(counts,2))/50)*50]);
for y = 1:2
    midpoints = [counts(y,1)/2, counts(y,1)+counts(y,2)/2];
    for i = 1:2
        text(ax, midpoints(i), y, string(counts(y,i)), 'Color', 'white', ...
            'FontSize', 18, 'FontWeight', 'bold', 'HorizontalAlignment', 'center');
    end
end
xlabel(ax, 'Number of alerts', 'Color', ink, 'FontSize', 14);
key = legend(ax, bars, {'Correct detections', 'False alerts'}, ...
    'Orientation', 'horizontal', 'Location', 'northoutside', 'Box', 'off', ...
    'TextColor', ink, 'FontSize', 14);
key.Units = 'normalized';
key.Position(1:2) = [0.145 0.875];
printFigure(fig, file);
end

function [fig, ax] = plotFrame(sizePixels, paper, ink, position)
fig = figure('Visible', 'off', 'Color', paper, 'Position', [20 20 sizePixels], ...
    'DefaultAxesFontName', 'Arial', 'DefaultTextFontName', 'Arial', 'InvertHardcopy', 'off');
ax = axes(fig, 'Position', position, 'Color', paper, 'XColor', ink, 'YColor', ink, ...
    'FontSize', 12, 'Box', 'off', 'TickDir', 'out', 'TickLength', [0 0], ...
    'GridColor', ink, 'GridAlpha', 0.15, 'YGrid', 'on');
hold(ax, 'on');
end

function printFigure(fig, file)
fig.PaperPositionMode = 'auto';
print(fig, file, '-dpng', '-r144');
end
