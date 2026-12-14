/* Minimal MPI model for testing APP scaling and tracing. */

#include <mpi.h>

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <ctime>
#include <string>
#include <vector>

namespace {

struct Component {
    std::string name;
    long cells = 0;
    int ranks = -1;        /**< -1 means the layout assigns ranks automatically. */
    int first_rank = 0;
    long cells_per_rank = 0;
    MPI_Comm comm = MPI_COMM_NULL;
    double mean_step_s = 0.0;
    double min_step_s = 0.0;
    double max_step_s = 0.0;
    double wall_s = 0.0;
};

struct Options {
    std::vector<std::string> component_names;
    std::vector<long> component_ranks;   /**< -1 = let the toy split the ranks evenly. */
    std::vector<long> component_cells;
    int steps = 20;
    double dt = 1800.0;
    int work = 200;
    std::string report = "toy-timing.output";
    bool quiet = false;
};

void usage(std::FILE *stream)
{
    std::fprintf(stream,
        "usage: toy [options]\n"
        "\n"
        "  --components NAME[:RANKS],...  component blocks, in rank order (default atmos,ocean)\n"
        "  --grid NAME:CELLS,...          grid points per component (default 100000)\n"
        "  --steps N                      timesteps to run (default 20)\n"
        "  --dt SECONDS                   simulated seconds per timestep (default 1800)\n"
        "  --work N                       grid sweeps per timestep, the cost knob (default 200)\n"
        "  --report FILE                  performance report path (default toy-timing.output)\n"
        "  --quiet                        no per-timestep output\n"
        "  --help                         this message\n");
}

// Parse comma-separated NAME[:NUMBER] entries.
void parse_list(const std::string &spec, std::vector<std::string> &names,
                std::vector<long> &values, const char *option)
{
    size_t pos = 0;
    while (pos <= spec.size()) {
        const size_t next = spec.find(',', pos);
        const std::string item = spec.substr(pos, next == std::string::npos ? std::string::npos : next - pos);
        if (!item.empty()) {
            const size_t colon = item.find(':');
            const std::string name = item.substr(0, colon);
            long value = -1;
            if (colon != std::string::npos) {
                const std::string number = item.substr(colon + 1);
                char *end = nullptr;
                value = std::strtol(number.c_str(), &end, 10);
                if (number.empty() || *end != '\0' || value <= 0) {
                    std::fprintf(stderr, "[toy] %s: '%s' is not a positive integer\n", option, number.c_str());
                    std::exit(1);
                }
            }
            names.push_back(name);
            values.push_back(value);
        }
        if (next == std::string::npos) {
            break;
        }
        pos = next + 1;
    }
    if (names.empty()) {
        std::fprintf(stderr, "[toy] %s needs at least one name\n", option);
        std::exit(1);
    }
}

Options parse_args(int argc, char *argv[])
{
    Options opt;
    std::string components = "atmos,ocean";
    std::vector<std::string> grid_names;
    std::vector<long> grid_cells;

    for (int i = 1; i < argc; ++i) {
        const std::string arg = argv[i];
        const bool has_value = (i + 1 < argc);
        const std::string value = has_value ? argv[i + 1] : "";

        if (arg == "--help" || arg == "-h") {
            usage(stdout);
            std::exit(0);
        } else if (arg == "--components" && has_value) {
            components = value;
            ++i;
        } else if (arg == "--grid" && has_value) {
            parse_list(value, grid_names, grid_cells, "--grid");
            ++i;
        } else if (arg == "--steps" && has_value) {
            opt.steps = std::atoi(value.c_str());
            ++i;
        } else if (arg == "--dt" && has_value) {
            opt.dt = std::atof(value.c_str());
            ++i;
        } else if (arg == "--work" && has_value) {
            opt.work = std::atoi(value.c_str());
            ++i;
        } else if (arg == "--report" && has_value) {
            opt.report = value;
            ++i;
        } else if (arg == "--quiet") {
            opt.quiet = true;
        } else {
            std::fprintf(stderr, "[toy] unknown or incomplete option '%s'\n", arg.c_str());
            usage(stderr);
            std::exit(1);
        }
    }

    if (opt.steps <= 0 || opt.work <= 0 || opt.dt <= 0.0) {
        std::fprintf(stderr, "[toy] --steps, --work and --dt must be positive\n");
        std::exit(1);
    }

    parse_list(components, opt.component_names, opt.component_ranks, "--components");
    opt.component_cells.assign(opt.component_names.size(), 100000);
    for (size_t i = 0; i < grid_names.size(); ++i) {
        bool found = false;
        for (size_t c = 0; c < opt.component_names.size(); ++c) {
            if (opt.component_names[c] == grid_names[i]) {
                opt.component_cells[c] = grid_cells[i];
                found = true;
            }
        }
        if (!found) {
            std::fprintf(stderr, "[toy] --grid names '%s', which is not a component\n", grid_names[i].c_str());
            std::exit(1);
        }
    }

    return opt;
}

void resolve_layout(std::vector<Component> &comps, int world_size)
{
    long explicit_ranks = 0;
    int automatic = 0;
    for (const Component &comp : comps) {
        if (comp.ranks > 0) {
            explicit_ranks += comp.ranks;
        } else {
            ++automatic;
        }
    }

    const long left = world_size - explicit_ranks;
    if (automatic > 0) {
        if (left < automatic) {
            std::fprintf(stderr, "[toy] %d ranks cannot fill %zu components\n", world_size, comps.size());
            std::exit(1);
        }
        const long even = left / automatic;
        long remainder = left % automatic;
        for (Component &comp : comps) {
            if (comp.ranks > 0) {
                continue;
            }
            comp.ranks = static_cast<int>(even);
            if (remainder > 0) {
                ++comp.ranks;
                --remainder;
            }
        }
    }

    int next_rank = 0;
    for (Component &comp : comps) {
        comp.first_rank = next_rank;
        next_rank += comp.ranks;
        comp.cells_per_rank = comp.cells / comp.ranks + (comp.cells % comp.ranks != 0 ? 1 : 0);
        if (comp.cells_per_rank < 2) {
            std::fprintf(stderr, "[toy] component '%s' gets %ld cells for %d ranks, needs at least 2\n",
                         comp.name.c_str(), comp.cells, comp.ranks);
            std::exit(1);
        }
    }
    if (next_rank != world_size) {
        std::fprintf(stderr, "[toy] the layout uses %d ranks but mpirun gave %d\n", next_rank, world_size);
        std::exit(1);
    }
}

// Grid sweeps keep runtime proportional to the per-rank resolution.
double compute_slab(double *field, long n, int work)
{
    for (int sweep = 0; sweep < work; ++sweep) {
        for (long i = 1; i + 1 < n; ++i) {
            field[i] = 0.5 * (field[i - 1] + field[i + 1]) * 1.0000001;
        }
    }
    return field[n / 2];
}

/* Keep this out of line: Extrae and magicCut use it as a repeated timestep event. */
extern "C" __attribute__((noinline)) double toy_component_step(double *field, long n, int work)
{
    return compute_slab(field, n, work);
}

extern "C" __attribute__((noinline)) void toy_coupler_exchange(double local, double *sum)
{
    MPI_Allreduce(&local, sum, 1, MPI_DOUBLE, MPI_SUM, MPI_COMM_WORLD);
}

/* Align ranks at timestep boundaries so the trace has a clean repeating region. */
extern "C" __attribute__((noinline)) void toy_timestep_begin(void)
{
    MPI_Barrier(MPI_COMM_WORLD);
}

extern "C" __attribute__((noinline)) void toy_timestep_end(void)
{
}

double mean_of(const std::vector<double> &values)
{
    double sum = 0.0;
    for (double value : values) {
        sum += value;
    }
    return values.empty() ? 0.0 : sum / static_cast<double>(values.size());
}

double min_of(const std::vector<double> &values)
{
    double result = values.empty() ? 0.0 : values[0];
    for (double value : values) {
        result = value < result ? value : result;
    }
    return result;
}

double max_of(const std::vector<double> &values)
{
    double result = 0.0;
    for (double value : values) {
        result = value > result ? value : result;
    }
    return result;
}

double sypd_of(const Options &opt, double wall_s)
{
    const double years = opt.steps * opt.dt / 86400.0 / 365.0;
    return wall_s > 0.0 ? years * 86400.0 / wall_s : 0.0;
}

/* Keep the summary row and speed line compatible with APP post-processing. */
bool write_report(const Options &opt, const std::vector<Component> &comps,
                  const std::vector<std::vector<double>> &series, const std::vector<double> &coupler,
                  const std::vector<double> &step_wall, double wall_s, double checksum)
{
    std::FILE *out = std::fopen(opt.report.c_str(), "w");
    if (out == nullptr) {
        std::fprintf(stderr, "[toy] cannot write the report '%s'\n", opt.report.c_str());
        return false;
    }

    char stamp[32] = "";
    const std::time_t now = std::time(nullptr);
    std::strftime(stamp, sizeof(stamp), "%Y-%m-%dT%H:%M:%S", std::localtime(&now));

    const double years = opt.steps * opt.dt / 86400.0 / 365.0;

    std::fprintf(out, "# TOY performance report\n");
    std::fprintf(out, "# generated: %s\n", stamp);
    std::fprintf(out, "# steps: %d   dt: %.1f s   work: %d   simulated years: %.8f\n",
                 opt.steps, opt.dt, opt.work, years);
    std::fprintf(out, "# layout: ");
    for (const Component &comp : comps) {
        std::fprintf(out, "%s=%d-%d ", comp.name.c_str(), comp.first_rank,
                     comp.first_rank + comp.ranks - 1);
    }
    std::fprintf(out, "\n");
    std::fprintf(out, "#\n");
    std::fprintf(out, "# summary (seconds; sypd = simulated years per wall day)\n");
    std::fprintf(out, "component,ranks,first_rank,last_rank,cells,cells_per_rank,"
                      "mean_step_s,min_step_s,max_step_s,wall_s,sypd\n");

    for (size_t c = 0; c < comps.size(); ++c) {
        const Component &comp = comps[c];
        const double wall = comp.mean_step_s * opt.steps;
        std::fprintf(out, "%s,%d,%d,%d,%ld,%ld,%.6f,%.6f,%.6f,%.6f,%.8f\n",
                     comp.name.c_str(), comp.ranks, comp.first_rank,
                     comp.first_rank + comp.ranks - 1, comp.cells, comp.cells_per_rank,
                     comp.mean_step_s, comp.min_step_s, comp.max_step_s, wall,
                     wall > 0.0 ? years * 86400.0 / wall : 0.0);
    }

    const double coupler_mean = mean_of(coupler);
    const int last_rank = comps.back().first_rank + comps.back().ranks - 1;
    std::fprintf(out, "coupler,%d,,,,,%.6f,%.6f,%.6f,%.6f,\n", last_rank + 1, coupler_mean,
                 min_of(coupler), max_of(coupler), coupler_mean * opt.steps);

    const double total_step_mean = mean_of(step_wall);
    std::fprintf(out, "total,%d,0,%d,,,%.6f,%.6f,%.6f,%.6f,%.8f\n", last_rank + 1, last_rank,
                 total_step_mean, min_of(step_wall), max_of(step_wall), wall_s,
                 wall_s > 0.0 ? years * 86400.0 / wall_s : 0.0);
    std::fprintf(out, "Model speed excl overhead: %.6f\n",
                 total_step_mean > 0.0 ? years * 86400.0 / (total_step_mean * opt.steps) : 0.0);
    std::fprintf(out, "# checksum: %.6e\n", checksum);
    std::fprintf(out, "#\n");
    std::fprintf(out, "# timeseries (seconds per timestep, max over the ranks of the component)\n");
    std::fprintf(out, "ts,component,seconds\n");
    for (int step = 0; step < opt.steps; ++step) {
        for (size_t c = 0; c < comps.size(); ++c) {
            std::fprintf(out, "%d,%s,%.6f\n", step, comps[c].name.c_str(), series[c][step]);
        }
        std::fprintf(out, "%d,coupler,%.6f\n", step, coupler[step]);
        std::fprintf(out, "%d,total,%.6f\n", step, step_wall[static_cast<size_t>(step)]);
    }
    const bool write_failed = std::ferror(out) != 0;
    const bool close_failed = std::fclose(out) != 0;
    if (write_failed || close_failed) {
        std::fprintf(stderr, "[toy] failed while writing the report '%s'\n", opt.report.c_str());
        return false;
    }
    return true;
}

}  // namespace

int main(int argc, char *argv[])
{
    const Options opt = parse_args(argc, argv);

    MPI_Init(&argc, &argv);
    int world_size = 0;
    int world_rank = 0;
    MPI_Comm_size(MPI_COMM_WORLD, &world_size);
    MPI_Comm_rank(MPI_COMM_WORLD, &world_rank);

    std::vector<Component> comps(opt.component_names.size());
    for (size_t c = 0; c < comps.size(); ++c) {
        comps[c].name = opt.component_names[c];
        comps[c].ranks = static_cast<int>(opt.component_ranks[c]);
        comps[c].cells = opt.component_cells[c];
    }
    resolve_layout(comps, world_size);

    const int ncomp = static_cast<int>(comps.size());
    int my_component = -1;
    for (int c = 0; c < ncomp; ++c) {
        const Component &comp = comps[static_cast<size_t>(c)];
        if (world_rank >= comp.first_rank && world_rank < comp.first_rank + comp.ranks) {
            my_component = c;
        }
    }
    for (int c = 0; c < ncomp; ++c) {
        MPI_Comm_split(MPI_COMM_WORLD, c == my_component ? c : MPI_UNDEFINED, world_rank,
                       &comps[static_cast<size_t>(c)].comm);
    }

    Component &mine = comps[static_cast<size_t>(my_component)];
    int component_rank = 0;
    MPI_Comm_rank(mine.comm, &component_rank);
    const long slab = mine.cells / mine.ranks + (component_rank < mine.cells % mine.ranks ? 1 : 0);
    std::vector<double> field(static_cast<size_t>(slab), 0.5 + 1e-6 * world_rank);

    if (world_rank == 0 && !opt.quiet) {
        std::printf("[toy] %d ranks, %zu components, %d steps, dt %.0f s, work %d\n",
                    world_size, comps.size(), opt.steps, opt.dt, opt.work);
        for (const Component &comp : comps) {
            std::printf("[toy]   %-8s ranks %d-%d (%d) grid %ld cells (%ld/rank)\n",
                        comp.name.c_str(), comp.first_rank, comp.first_rank + comp.ranks - 1,
                        comp.ranks, comp.cells, comp.cells / comp.ranks);
        }
    }

    std::vector<std::vector<double>> series(comps.size(), std::vector<double>(static_cast<size_t>(opt.steps), 0.0));
    std::vector<double> coupler(static_cast<size_t>(opt.steps), 0.0);
    std::vector<double> step_wall(static_cast<size_t>(opt.steps), 0.0);
    std::vector<double> gathered(static_cast<size_t>(ncomp) + 2, 0.0);

    double checksum = 0.0;
    double sum = 0.0;
    MPI_Barrier(MPI_COMM_WORLD);
    const double wall_start = MPI_Wtime();

    for (int step = 0; step < opt.steps; ++step) {
        toy_timestep_begin();
        const double step_start = MPI_Wtime();

        const double compute_start = MPI_Wtime();
        checksum = toy_component_step(field.data(), slab, opt.work);
        const double compute_s = MPI_Wtime() - compute_start;

        const double coupler_start = MPI_Wtime();
        toy_coupler_exchange(checksum, &sum);
        const double coupler_s = MPI_Wtime() - coupler_start;

        std::fill(gathered.begin(), gathered.end(), 0.0);
        gathered[static_cast<size_t>(my_component)] = compute_s;
        gathered[static_cast<size_t>(ncomp)] = coupler_s;
        gathered[static_cast<size_t>(ncomp) + 1] = MPI_Wtime() - step_start;
        MPI_Allreduce(MPI_IN_PLACE, gathered.data(), ncomp + 2, MPI_DOUBLE, MPI_MAX, MPI_COMM_WORLD);

        for (int c = 0; c < ncomp; ++c) {
            series[static_cast<size_t>(c)][static_cast<size_t>(step)] = gathered[static_cast<size_t>(c)];
        }
        coupler[static_cast<size_t>(step)] = gathered[static_cast<size_t>(ncomp)];
        step_wall[static_cast<size_t>(step)] = gathered[static_cast<size_t>(ncomp) + 1];

        toy_timestep_end();

        if (world_rank == 0 && !opt.quiet) {
            std::printf("[toy] ts %*d/%d", 3, step + 1, opt.steps);
            for (int c = 0; c < ncomp; ++c) {
                std::printf(" %s=%.4fs", comps[static_cast<size_t>(c)].name.c_str(),
                            gathered[static_cast<size_t>(c)]);
            }
            std::printf(" coupler=%.5fs step=%.4fs\n", gathered[static_cast<size_t>(ncomp)],
                        step_wall[static_cast<size_t>(step)]);
            std::fflush(stdout);
        }
    }

    MPI_Barrier(MPI_COMM_WORLD);
    const double wall_s = MPI_Wtime() - wall_start;

    for (size_t c = 0; c < comps.size(); ++c) {
        comps[c].mean_step_s = mean_of(series[c]);
        comps[c].min_step_s = min_of(series[c]);
        comps[c].max_step_s = max_of(series[c]);
        comps[c].wall_s = comps[c].mean_step_s * opt.steps;
    }

    const double total_step_mean = mean_of(step_wall);

    int report_status = 0;
    if (world_rank == 0) {
        if (!write_report(opt, comps, series, coupler, step_wall, wall_s, sum)) {
            report_status = 1;
        }
        if (report_status == 0 && !opt.quiet) {
            std::printf("[toy] %d steps in %.4f s\n", opt.steps, wall_s);
            for (const Component &comp : comps) {
                std::printf("[toy]   %-8s mean step %.4f s   wall %.4f s   sypd %.6f\n",
                            comp.name.c_str(), comp.mean_step_s, comp.wall_s,
                            sypd_of(opt, comp.wall_s));
            }
            std::printf("[toy]   %-8s mean step %.4f s   wall %.4f s   sypd %.6f\n", "total",
                        total_step_mean, wall_s, sypd_of(opt, wall_s));
            std::printf("[toy] report written to %s\n", opt.report.c_str());
        }
    }

    MPI_Bcast(&report_status, 1, MPI_INT, 0, MPI_COMM_WORLD);

    for (Component &comp : comps) {
        if (comp.comm != MPI_COMM_NULL) {
            MPI_Comm_free(&comp.comm);
        }
    }
    MPI_Finalize();
    return report_status;
}
