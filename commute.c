/*
 * commute.c - Bremen commute comparer
 *
 * Compares walking, cycling and tram/bus for ONE regular trip and tells
 * you which is cheapest, fastest and best overall once you put a price on
 * your time ("value of time" in EUR per hour).
 *
 * Usage:
 *   ./commute <distance_km> <trips_per_month> <single_ticket_eur>
 *             <monthly_pass_eur> <bike_cost_per_km> <tram_wait_min>
 *             <value_of_time_eur_per_hour>
 *
 * Example:
 *   ./commute 6 40 3.20 49 0.05 6 8
 *
 * Output: one JSON object on stdout (easy for server.py and the tests).
 * Errors: JSON {"error": "..."} on stdout and exit code 1.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

/* ---- model constants (our assumptions; change them and document in README) ---- */
#define WALK_KMH        5.0   /* average walking speed                          */
#define BIKE_KMH       15.0   /* average city cycling speed                     */
#define TRAM_KMH       22.0   /* average tram/bus speed incl. stops, no waiting */
#define BIKE_OVERHEAD   3.0   /* minutes: unlock, lock, find parking            */
#define TRAM_ACCESS     8.0   /* minutes: walk to stop + from stop at the end   */
#define WALK_MAX_KM     6.0   /* above this, walking is flagged "not realistic" */
#define MAX_DISTANCE  100.0
#define MAX_TRIPS     500.0

typedef struct {
    const char *name;
    double minutes_per_trip;
    double cost_per_month;
    double time_hours_per_month;
    double score;      /* monthly cost + monthly time * value of time (lower = better) */
    int    feasible;
} Mode;

static int fail(const char *msg)
{
    printf("{\"error\": \"%s\"}\n", msg);
    return 1;
}

/* Parse a strictly numeric argument. Returns 0 on success. */
static int parse_num(const char *s, double *out)
{
    char *end = NULL;
    double v = strtod(s, &end);
    if (end == s || *end != '\0' || !isfinite(v))
        return -1;
    *out = v;
    return 0;
}

/* Cheapest tram cost per month: single tickets or the monthly pass. */
static double tram_monthly_cost(double trips, double single, double pass)
{
    double singles = trips * single;
    return singles < pass ? singles : pass;
}

int main(int argc, char **argv)
{
    if (argc != 8)
        return fail("expected 7 arguments: distance_km trips_per_month "
                    "single_ticket_eur monthly_pass_eur bike_cost_per_km "
                    "tram_wait_min value_of_time_eur_per_hour");

    double a[7];
    for (int i = 0; i < 7; i++)
        if (parse_num(argv[i + 1], &a[i]) != 0)
            return fail("all arguments must be plain numbers");

    double dist = a[0], trips = a[1], single = a[2], pass = a[3];
    double bike_km_cost = a[4], wait = a[5], vot = a[6];

    if (dist <= 0 || dist > MAX_DISTANCE)  return fail("distance_km must be > 0 and <= 100");
    if (trips <= 0 || trips > MAX_TRIPS)   return fail("trips_per_month must be > 0 and <= 500");
    if (single < 0 || pass < 0)            return fail("ticket prices cannot be negative");
    if (bike_km_cost < 0)                  return fail("bike_cost_per_km cannot be negative");
    if (wait < 0 || wait > 120)            return fail("tram_wait_min must be between 0 and 120");
    if (vot < 0)                           return fail("value_of_time cannot be negative");

    Mode m[3];

    /* walking */
    m[0].name = "walk";
    m[0].minutes_per_trip = dist / WALK_KMH * 60.0;
    m[0].cost_per_month = 0.0;
    m[0].feasible = dist <= WALK_MAX_KM;

    /* cycling */
    m[1].name = "bike";
    m[1].minutes_per_trip = dist / BIKE_KMH * 60.0 + BIKE_OVERHEAD;
    m[1].cost_per_month = dist * trips * bike_km_cost;
    m[1].feasible = 1;

    /* tram / bus */
    m[2].name = "tram";
    m[2].minutes_per_trip = dist / TRAM_KMH * 60.0 + wait + TRAM_ACCESS;
    m[2].cost_per_month = tram_monthly_cost(trips, single, pass);
    m[2].feasible = 1;

    int cheapest = -1, fastest = -1, best = -1;
    for (int i = 0; i < 3; i++) {
        m[i].time_hours_per_month = m[i].minutes_per_trip * trips / 60.0;
        m[i].score = m[i].cost_per_month + m[i].time_hours_per_month * vot;
        if (!m[i].feasible)
            continue;
        if (cheapest < 0 || m[i].cost_per_month < m[cheapest].cost_per_month) cheapest = i;
        if (fastest  < 0 || m[i].minutes_per_trip < m[fastest].minutes_per_trip) fastest = i;
        if (best     < 0 || m[i].score < m[best].score) best = i;
    }

    /* break-even: from how many trips per month is the pass cheaper than singles? */
    int breakeven = -1;
    if (single > 0 && pass > 0)
        breakeven = (int)ceil(pass / single);

    printf("{\n");
    printf("  \"modes\": [\n");
    for (int i = 0; i < 3; i++) {
        printf("    {\"name\": \"%s\", \"minutes_per_trip\": %.1f, "
               "\"cost_per_month\": %.2f, \"hours_per_month\": %.1f, "
               "\"score\": %.2f, \"feasible\": %s}%s\n",
               m[i].name, m[i].minutes_per_trip, m[i].cost_per_month,
               m[i].time_hours_per_month, m[i].score,
               m[i].feasible ? "true" : "false", i < 2 ? "," : "");
    }
    printf("  ],\n");
    printf("  \"cheapest\": \"%s\",\n", m[cheapest].name);
    printf("  \"fastest\": \"%s\",\n", m[fastest].name);
    printf("  \"best_overall\": \"%s\",\n", m[best].name);
    printf("  \"pass_breakeven_trips\": %d,\n", breakeven);
    printf("  \"pass_worth_it\": %s\n",
           (breakeven > 0 && trips >= breakeven) ? "true" : "false");
    printf("}\n");
    return 0;
}
