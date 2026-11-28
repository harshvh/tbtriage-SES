################################################################################
#  TB TRIAGE+  --  Socioeconomic analysis
#  03_figures.R
#
#  Purpose : Draw the published figures from the participant-level extracts
#            written by 02_analysis.do.
#
#  Inputs  : INTERMEDIATE/graph1_data_triage.csv    day-1 out-of-pocket costs
#            INTERMEDIATE/graph2_data_triage.csv    day-56 out-of-pocket costs
#            INTERMEDIATE/graphS1_data_triage.csv   day-1 costs, ACF vs PCF
#            INTERMEDIATE/graph3_data_triage.csv    household income
#            INTERMEDIATE/graphS2_data_triage.csv   household income, ACF vs PCF
#            All five are RESTRICTED participant-level files and are not in
#            this repository.
#
#  Outputs : RESULTS/OOP_D1_vSE.png     Figure 2
#            RESULTS/OOP_D56_vSE.png    Figure 3
#            RESULTS/F3.png             Figure 4 (F3.1 and F3.2 combined)
#            RESULTS/FS1.png            Supplementary Figure S1
#            RESULTS/FS2.png            Supplementary Figure S2
#
#  Software: R 4.4.1.
#
#  NOTE: 02_analysis.do writes these CSVs to $INTERMEDIATE. The original
#  version of this script read them from a different directory than the one
#  Stata wrote them to; both now point at the same place.
################################################################################

rm(list = ls())
library(ggplot2)
library(ggalt)
library(tidyr)
library(dplyr)
library(patchwork)
library(cowplot)
library(DescTools)

# ---- Paths -------------------------------------------------------------------
# ROOT is the only path you need to set. It must point at the directory that
# holds the restricted participant-level extracts and where figures are saved.
ROOT         <- "."
INTERMEDIATE <- file.path(ROOT, "intermediate")
RESULTS      <- file.path(ROOT, "Results")
dir.create(RESULTS, showWarnings = FALSE, recursive = TRUE)
d1 <- read.csv(file.path(INTERMEDIATE, "graph1_data_triage.csv"))
d56 <- read.csv(file.path(INTERMEDIATE, "graph2_data_triage.csv"))
d1_acf = read.csv(file.path(INTERMEDIATE, "graphS1_data_triage.csv"))
hh_income = read.csv(file.path(INTERMEDIATE, "graph3_data_triage.csv"))
hh_income_pcf = read.csv(file.path(INTERMEDIATE, "graphS2_data_triage.csv"))

# Define named vector of colours
custom_colors <- c(
  "Travel" = "#1f77b4",          # Blue
  "Accommodation" = "#ff7f0e",   # Orange
  "Consultation" = "#2ca02c",    # Green
  "Food" = "#ffd700",            # Red
  "Lab" = "#9467bd",             # Purple
  "Medication" = "#8c564b",      # Brown
  "Other" = "#e377c2",           # Pink
  "Hospitalisation" = "#7f7f7f"  # Grey
)

#---------------------------------------
# HH OOP expenses D1
#---------------------------------------
# Convert SES to numeric
df1 <- d1 %>%
  mutate(
    asset_index2 = case_when(
      asset_index == "Low"    ~ 1,
      asset_index == "Middle"     ~ 2,
      asset_index == "High"  ~ 3,
      TRUE ~ NA_real_
    )
  )
# Clean
df1 <- df1 %>%
  select(-d1moop5_ot, -d1moop6_medtb, -d1moop7_medot, -d1mooprefyn, -d1mooprefyn_spec, -d1mooptot_der, -d1nmooptot, -d1nmooptot_der, -d1moop3_imag, -d1moop4_lab, -asset_index_sa, -asset_index_ls, -d1mooptot_est)

cols_to_check <- c("d1moop1_day", "d1moop2_cons", "d1moop34", "d1nmoop1_travel", "d1nmoop2_food", "d1nmoop3_ot")  # replace with your column names
df1 <- df1 %>%
  filter(rowSums(is.na(select(., all_of(cols_to_check)))) < length(cols_to_check))

# to USD
df1 <- df1 %>%
  mutate(across(
    .cols = -c(country, asset_index, asset_index2),
    .fns = ~ . * 0.05424
  ))

# Step 1: Define cost columns
cost_columns <- c("d1moop1_day", "d1moop2_cons", "d1moop34", "d1nmoop1_travel", "d1nmoop2_food", "d1nmoop3_ot")

# Step 2: Calculate group-wise means (including "Overall")
df_country <- df1 %>%
  select(country, asset_index2, asset_index, all_of(cost_columns)) %>%
  group_by(country, asset_index2, asset_index) %>%
  summarise(across(all_of(cost_columns), ~ mean(.x, na.rm = TRUE)), .groups = "drop")

df_overall <- df1 %>%
  select(asset_index2, asset_index, all_of(cost_columns)) %>%
  group_by(asset_index2, asset_index) %>%
  summarise(across(all_of(cost_columns), ~ mean(.x, na.rm = TRUE)), .groups = "drop") %>%
  mutate(country = "Overall")

# Combine
df_bar <- bind_rows(df_overall, df_country) %>%
  pivot_longer(cols = all_of(cost_columns), names_to = "Cost_Component", values_to = "Mean_Cost")

# Step 3: Clean up labels
df_bar$Cost_Component <- recode(df_bar$Cost_Component,
                                d1moop1_day = "Hospitalisation",
                                d1moop2_cons = "Consultation",
                                d1moop34 = "Lab",
                                d1nmoop1_travel = "Travel",
                                d1nmoop2_food = "Food",
                                d1nmoop3_ot = "Other"
)

# Ensure correct facet order: Overall first
df_bar$country <- factor(df_bar$country, levels = c("Overall", "South Africa", "Lesotho"))

# Step 4: Plot
df_bar_filtered <- df_bar %>%
  filter(country != "Overall")
df_bar_filtered$Cost_Component <- factor(
  df_bar_filtered$Cost_Component,
  levels = c("Consultation", "Food", "Hospitalisation", "Lab", "Travel", "Other")
)


############ ADD SE
df12 <- df1 %>%
  mutate(total_cost = rowSums(select(., matches("^d1moop|^d1nmoop")), na.rm = TRUE))

# Winsorise
df12 <- df12 %>%
  group_by(country, asset_index) %>%
  mutate(
    lower = quantile(total_cost, 0.05, na.rm = TRUE),
    upper = quantile(total_cost, 0.95, na.rm = TRUE),
    total_cost_wins = pmin(pmax(total_cost, lower), upper)
  ) %>%
  ungroup() %>%
  select(-lower, -upper)
df_summary <- df12 %>%
  group_by(country, asset_index) %>%
  summarise(
    mean_cost = mean(total_cost_wins, na.rm = TRUE),
    se = sd(total_cost_wins, na.rm = TRUE) / sqrt(n()),
    tval = qt(0.975, df = n() - 1),
    lower_ci = mean_cost - tval * se,
    upper_ci = mean_cost + tval * se,
    .groups = "drop"
  )

######### PLOT
df_plot <- df_bar_filtered %>%
  left_join(df_summary %>%
              select(country, asset_index, lower_ci, upper_ci),
            by = c("country", "asset_index"))

df_plot_cumsum <- df_plot %>%
  group_by(country, asset_index) %>%
  arrange(country, asset_index, Cost_Component) %>%
  mutate(
    bar_top = cumsum(Mean_Cost)
  ) %>%
  ungroup()

df_error <- df_plot_cumsum %>%
  group_by(country, asset_index) %>%
  slice_tail(n = 1) %>%
  ungroup()

########

df_errorbars <- df_bar_filtered %>%
  group_by(country, asset_index, asset_index2) %>%
  summarise(
    top = sum(Mean_Cost, na.rm = TRUE),
    lower_ci = df_summary$lower_ci[match(paste(country, asset_index), paste(df_summary$country, df_summary$asset_index))],
    upper_ci = df_summary$upper_ci[match(paste(country, asset_index), paste(df_summary$country, df_summary$asset_index))],
    .groups = "drop"
  )

df_errorbars <- df_errorbars %>%
  mutate(lower_ci = pmax(lower_ci, 0))

final_plot = ggplot(df_bar_filtered, aes(x = factor(asset_index2), y = Mean_Cost, fill = Cost_Component)) +
  geom_bar(stat = "identity") +
  geom_errorbar(data = df_errorbars,
                aes(x = factor(asset_index2), ymin = lower_ci, ymax = upper_ci),
                width = 0.2, colour = "black", inherit.aes = FALSE) +
  scale_fill_manual(values = custom_colors) +
  scale_x_discrete(labels = df_bar_filtered$asset_index[match(unique(df_bar_filtered$asset_index2), df_bar_filtered$asset_index2)]) +
  scale_y_continuous(limits = c(0, 15), breaks = c(0,5,10,15)) +
  facet_wrap(~ country, nrow = 1) +
  labs(x = "Asset Index", y = "Mean Cost (USD)") +
  theme_minimal(base_size = 14) +
  theme(
    legend.position = "bottom",
    legend.title = element_blank(),
    legend.text = element_text(size = 10),
    strip.text = element_text(size = 13),
    axis.text = element_text(size = 11),
    axis.title = element_text(size = 13)
  )

final_plot

# Save plot
ggsave(file.path(RESULTS, "OOP_D1_vSE.png"), final_plot, width = 12, height = 6, dpi = 800)


#---------------------------------------
# HH OOP expenses D56
#---------------------------------------
# Convert SES to numericr

df1 <- d56 %>%
  mutate(
    asset_index2 = case_when(
      asset_index == "Low"    ~ 1,
      asset_index == "Middle"     ~ 2,
      asset_index == "High"  ~ 3,
      TRUE ~ NA_real_
    )
  )
# Clean
df1 <- df1 %>%
  select(-d56tbfucost5_imag, -d56tbfucost7_procot, -asset_index_sa, -d56tbfucost8_medtb, -asset_index_ls)

cols_to_check <- c("d56tbfucost1_travel", "d56tbfucost2_acc", "d56tbfucost3_cons", "d56tbfucost4_food", "d56tbfucost6_tests", "d56tbfucost9_medot", "d56tbfucost10_ot")  # replace with your column names
df1 <- df1 %>%
  filter(rowSums(is.na(select(., all_of(cols_to_check)))) < length(cols_to_check))

# to USD
df1 <- df1 %>%
  mutate(across(
    .cols = -c(country, asset_index, asset_index2),
    .fns = ~ . * 0.05424
  ))

df1 <- df1 %>%
  mutate(totaloop = rowSums(across(c(
    d56tbfucost1_travel,
    d56tbfucost2_acc,
    d56tbfucost3_cons,
    d56tbfucost4_food,
    d56tbfucost6_tests,
    d56tbfucost9_medot,
    d56tbfucost10_ot
  ))))

# Step 1: Define cost columns
cost_columns <- c(
  "d56tbfucost1_travel", "d56tbfucost2_acc", "d56tbfucost3_cons",
  "d56tbfucost4_food", "d56tbfucost6_tests", "d56tbfucost9_medot",
  "d56tbfucost10_ot"
)

# Step 2: Calculate group-wise means (including "Overall")
df_country <- df1 %>%
  select(country, asset_index2, asset_index, all_of(cost_columns)) %>%
  group_by(country, asset_index2, asset_index) %>%
  summarise(across(all_of(cost_columns), ~ mean(.x, na.rm = TRUE)), .groups = "drop")

df_overall <- df1 %>%
  select(asset_index2, asset_index, all_of(cost_columns)) %>%
  group_by(asset_index2, asset_index) %>%
  summarise(across(all_of(cost_columns), ~ mean(.x, na.rm = TRUE)), .groups = "drop") %>%
  mutate(country = "Overall")

# Combine
df_bar <- bind_rows(df_overall, df_country) %>%
  pivot_longer(cols = all_of(cost_columns), names_to = "Cost_Component", values_to = "Mean_Cost")

# Step 3: Clean up labels
df_bar$Cost_Component <- recode(df_bar$Cost_Component,
                                d56tbfucost1_travel = "Travel",
                                d56tbfucost2_acc = "Accommodation",
                                d56tbfucost3_cons = "Consultation",
                                d56tbfucost4_food = "Food",
                                d56tbfucost6_tests = "Lab",
                                d56tbfucost9_medot = "Medication",
                                d56tbfucost10_ot = "Other"
)

# Ensure correct facet order: Overall first
df_bar$country <- factor(df_bar$country, levels = c("Overall", "South Africa", "Lesotho"))

# Step 4: Plot
df_bar_filtered <- df_bar %>%
  filter(country != "Overall")

df_bar_filtered$Cost_Component <- factor(
  df_bar_filtered$Cost_Component,
  levels = c("Accommodation", "Consultation", "Food", "Lab", "Medication", "Travel", "Other")
)


############ ADD SE
df12 <- df1 %>%
  mutate(total_cost = rowSums(select(., matches("^d56tbfucost")) %>%
                                select(-all_of(c("d56tbfucosttot_der", "d56tbfucosttot"))),
                              na.rm = TRUE))

# Winsorise
df12 <- df12 %>%
  group_by(country, asset_index) %>%
  mutate(
    lower = quantile(total_cost, 0.05, na.rm = TRUE),
    upper = quantile(total_cost, 0.95, na.rm = TRUE),
    total_cost_wins = pmin(pmax(total_cost, lower), upper)
  ) %>%
  ungroup() %>%
  select(-lower, -upper)
df_summary <- df12 %>%
  group_by(country, asset_index) %>%
  summarise(
    mean_cost = mean(total_cost_wins, na.rm = TRUE),
    se = sd(total_cost_wins, na.rm = TRUE) / sqrt(n()),
    tval = qt(0.975, df = n() - 1),
    lower_ci = mean_cost - tval * se,
    upper_ci = mean_cost + tval * se,
    .groups = "drop"
  )

######### PLOT
df_plot <- df_bar_filtered %>%
  left_join(df_summary %>%
              select(country, asset_index, lower_ci, upper_ci),
            by = c("country", "asset_index"))

df_plot_cumsum <- df_plot %>%
  group_by(country, asset_index) %>%
  arrange(country, asset_index, Cost_Component) %>%
  mutate(
    bar_top = cumsum(Mean_Cost)
  ) %>%
  ungroup()

df_error <- df_plot_cumsum %>%
  group_by(country, asset_index) %>%
  slice_tail(n = 1) %>%
  ungroup()

########

df_errorbars <- df_bar_filtered %>%
  group_by(country, asset_index, asset_index2) %>%
  summarise(
    top = sum(Mean_Cost, na.rm = TRUE),
    lower_ci = df_summary$lower_ci[match(paste(country, asset_index), paste(df_summary$country, df_summary$asset_index))],
    upper_ci = df_summary$upper_ci[match(paste(country, asset_index), paste(df_summary$country, df_summary$asset_index))],
    .groups = "drop"
  )

df_errorbars <- df_errorbars %>%
  mutate(lower_ci = pmax(lower_ci, 0))

final_plot = ggplot(df_bar_filtered, aes(x = factor(asset_index2), y = Mean_Cost, fill = Cost_Component)) +
  geom_bar(stat = "identity") +
  geom_errorbar(data = df_errorbars,
                aes(x = factor(asset_index2), ymin = lower_ci, ymax = upper_ci),
                width = 0.2, colour = "black", inherit.aes = FALSE) +
  scale_fill_manual(values = custom_colors) +
  scale_x_discrete(labels = df_bar_filtered$asset_index[match(unique(df_bar_filtered$asset_index2), df_bar_filtered$asset_index2)]) +
  scale_y_continuous(breaks = c(0, 2, 4, 6, 8, 10)) +
  coord_cartesian(ylim = c(0, 10)) +
  facet_wrap(~ country, nrow = 1) +
  labs(x = "Asset Index", y = "Mean Cost (USD)") +
  theme_minimal(base_size = 14) +
  theme(
    legend.position = "bottom",
    legend.title = element_blank(),
    legend.text = element_text(size = 10),
    strip.text = element_text(size = 13),
    axis.text = element_text(size = 11),
    axis.title = element_text(size = 13)
  )


final_plot

# Save plot
ggsave(file.path(RESULTS, "OOP_D56_vSE.png"), final_plot, width = 12, height = 6, dpi = 800)


#---------------------------------------
# HH OOP expenses D1 by DIAG PATHWAY (ACF VS PCF)
#---------------------------------------
# Convert SES to numeric
df1 <- d1_acf %>%
  mutate(
    pcf2 = case_when(
      pcf == "ACF"    ~ 1,
      pcf == "PCF"     ~ 2,
      TRUE ~ NA_real_
    )
  )
# Clean
df1 <- df1 %>%
  select(-d1moop5_ot, -d1moop6_medtb, -d1moop7_medot, -d1mooprefyn, -d1mooprefyn_spec, -d1mooptot_der, -d1nmooptot, -d1nmooptot_der, -d1moop3_imag, -d1moop4_lab, -d1mooptot_est)

cols_to_check <- c("d1moop1_day", "d1moop2_cons", "d1moop34", "d1nmoop1_travel", "d1nmoop2_food", "d1nmoop3_ot")  # replace with your column names
df1 <- df1 %>%
  filter(rowSums(is.na(select(., all_of(cols_to_check)))) < length(cols_to_check))

# to USD
df1 <- df1 %>%
  mutate(across(
    .cols = -c(country, pcf, pcf2),
    .fns = ~ . * 0.05424
  ))

# Step 1: Define cost columns
cost_columns <- c("d1moop1_day", "d1moop2_cons", "d1moop34", "d1nmoop1_travel", "d1nmoop2_food", "d1nmoop3_ot")

# Step 2: Calculate group-wise means (including "Overall")
df_country <- df1 %>%
  select(country, pcf2, pcf, all_of(cost_columns)) %>%
  group_by(country, pcf2, pcf) %>%
  summarise(across(all_of(cost_columns), ~ mean(.x, na.rm = TRUE)), .groups = "drop")

df_overall <- df1 %>%
  select(pcf2, pcf, all_of(cost_columns)) %>%
  group_by(pcf2, pcf) %>%
  summarise(across(all_of(cost_columns), ~ mean(.x, na.rm = TRUE)), .groups = "drop") %>%
  mutate(country = "Overall")

# Combine
df_bar <- bind_rows(df_overall, df_country) %>%
  pivot_longer(cols = all_of(cost_columns), names_to = "Cost_Component", values_to = "Mean_Cost")

# Step 3: Clean up labels
df_bar$Cost_Component <- recode(df_bar$Cost_Component,
                                d1moop1_day = "Hospitalisation",
                                d1moop2_cons = "Consultation",
                                d1moop34 = "Lab",
                                d1nmoop1_travel = "Travel",
                                d1nmoop2_food = "Food",
                                d1nmoop3_ot = "Other"
)

# Ensure correct facet order: Overall first
df_bar$country <- factor(df_bar$country, levels = c("Overall", "South Africa", "Lesotho"))

# Step 4: Plot
df_bar_filtered <- df_bar %>%
  filter(country != "Overall")

df_bar_filtered$Cost_Component <- factor(
  df_bar_filtered$Cost_Component,
  levels = c("Consultation", "Food", "Hospitalisation", "Lab", "Travel", "Other")
)

final_plot = ggplot(df_bar_filtered, aes(x = factor(pcf2), y = Mean_Cost, fill = Cost_Component)) +
  geom_bar(stat = "identity") +
  scale_fill_manual(values = custom_colors) +
  scale_x_discrete(labels = df_bar_filtered$pcf[match(unique(df_bar_filtered$pcf2), df_bar_filtered$pcf2)]) +
  scale_y_continuous(limits = c(0, 5), breaks = 0:5) +
  facet_wrap(~ country, nrow = 1) +
  labs(x = "Diagnostic Pathway", y = "Mean Cost (USD)") +
  theme_minimal(base_size = 14) +
  theme(
    legend.position = "bottom",
    legend.title = element_blank(),
    legend.text = element_text(size = 10),
    strip.text = element_text(size = 13),
    axis.text = element_text(size = 11),
    axis.title = element_text(size = 13)
  )

final_plot

# Save plot
ggsave(file.path(RESULTS, "FS1.png"), final_plot, width = 12, height = 6, dpi = 800)


#---------------------------------------
# Figure 3. HH Incomes
#---------------------------------------
hh_income_clean <- hh_income %>%
  select(country, income_baseline, income_followup, asset_index, tbpos) %>%
  pivot_longer(cols = c(income_baseline, income_followup),
               names_to = "timepoint",
               values_to = "income") %>%
  filter(income <= 500) %>%
  mutate(timepoint = ifelse(timepoint == "income_baseline", "Baseline", "Follow-up"),
         timepoint = factor(timepoint, levels = c("Baseline", "Follow-up")),
         asset_index = factor(asset_index, levels = c("Low", "Middle", "High")))

hh_counts <- hh_income_clean %>%
  group_by(country, asset_index, timepoint) %>%
  summarise(n = sum(!is.na(income)), .groups = "drop")

# Plotting function
plot_country_income <- function(data, country_name) {
  dodge <- position_dodge(width = 0.7)
  
  ggplot(
    data = filter(data, country == country_name),
    aes(x = asset_index, y = income, fill = timepoint)
  ) +
    geom_boxplot(
      width = 0.6,
      outlier.shape = 16,
      outlier.size = 2,
      fatten = 1,
      position = dodge
    ) +
    geom_text(
      data = filter(hh_counts, country == country_name),
      aes(
        x = asset_index,
        y = 470,                    # adjust height if needed
        label = paste0("n = ", n),
        group = timepoint
      ),
      position = dodge,
      size = 3
    ) +
    scale_fill_manual(
      values = c("Baseline" = "#56B4E9", "Follow-up" = "#E69F00")
    ) +
    labs(
      title = if (country_name == "South Africa") "(A) Absolute incomes" else NULL,
      subtitle = country_name,
      y = "Monthly Household Income (USD)",
      x = if (country_name == "Lesotho") "SES group" else NULL
    ) +
    theme_minimal(base_size = 13) +
    theme(
      legend.position = if (country_name == "Lesotho") "bottom" else "none",
      legend.title = element_blank(),
      plot.title = element_text(hjust = 0.5, size = 15)
    ) +
    ylim(0, 470)
}

# Generate plots
p_sa <- plot_country_income(hh_income_clean, "South Africa")
p_ls <- plot_country_income(hh_income_clean, "Lesotho")

# Combine
combined_plot <- (p_sa / p_ls) +
  plot_annotation(
    title = "(A) Absolute incomes",
    theme = theme(
      plot.title = element_text(size = 16, hjust = 0.5, face = "bold")
    )
  )

combined_plot

# Create a combined label for grouped x-axis
hh_income_clean <- hh_income_clean %>%
  mutate(asset_time = interaction(asset_index, timepoint, sep = "_"))

ggsave(file.path(RESULTS, "F3.1.png"), combined_plot, width = 8, height = 10, dpi = 800)

# Step 1: Calculate income change
hh_income_diff <- hh_income %>%
  mutate(income_change = income_followup - income_baseline)

# Step 2: Define plotting function
plot_income_change <- function(data, country_name) {
  
  # Filter and prepare data
  df <- data %>%
    filter(country == country_name) %>%
    mutate(asset_index = factor(asset_index, levels = c("Low", "Middle", "High")))
  
  # Compute n per SES group
  df_counts <- df %>%
    group_by(asset_index) %>%
    summarise(n = sum(!is.na(income_change)), .groups = "drop")
  
  ggplot(df, aes(x = asset_index, y = income_change)) +
    geom_boxplot(
      fill = "grey70",
      width = 0.6,
      outlier.shape = 16,
      outlier.size = 2,
      fatten = 1
    ) +
    # Add n labels above the boxes
    geom_text(
      data = df_counts,
      aes(
        x = asset_index,
        y = 240,                      # height for labels (tweak if needed)
        label = paste0("n = ", n)
      ),
      size = 3
    ) +
    geom_hline(yintercept = 0, linetype = "dashed", colour = "grey50") +
    labs(
      title = if (country_name == "South Africa") "(B) Difference in incomes" else NULL,
      subtitle = country_name,
      y = "Change in Household Income (USD)",
      x = if (country_name == "Lesotho") "SES group" else NULL
    ) +
    theme_minimal(base_size = 13) +
    theme(
      legend.position = "none",
      plot.title = element_text(hjust = 0.5, size = 15)
    ) +
    ylim(-250, 250)
}


# Step 3: Generate plots
plot_sa_change <- plot_income_change(hh_income_diff, "South Africa")
plot_ls_change <- plot_income_change(hh_income_diff, "Lesotho")

# Step 4: Combine panels
combined_change_plot <- (plot_sa_change / plot_ls_change) +
  plot_annotation(
    title = "(B) Differences in incomes",
    theme = theme(
      plot.title = element_text(size = 16, hjust = 0.5, face = "bold")
    )
  )
combined_change_plot
ggsave(file.path(RESULTS, "F3.2.png"), combined_change_plot, width = 8, height = 10, dpi = 800)

# Combine
combined_fin <- combined_plot | combined_change_plot
combined_fin
ggsave(file.path(RESULTS, "F3.png"), combined_fin, width = 10, height = 11, dpi = 800)



#---------------------------------------
# Figure S2. HH Incomes ACF PCF for baseline
#---------------------------------------
# Filter and keep baseline data data
hh_income_clean <- hh_income_pcf %>%
  filter(income_baseline <= 1000, !is.na(income_baseline)) %>%
  mutate(
    pcf = factor(pcf, levels = c("ACF", "PCF")),
    country = factor(country, levels = c("South Africa", "Lesotho"))
  )

# Plotting function
plot_income_by_country <- function(df, country_name) {
  ggplot(filter(df, country == country_name),
         aes(x = pcf, y = income_baseline, fill = pcf)) +
    geom_boxplot(width = 0.6, outlier.shape = 16, outlier.size = 2) +
    scale_fill_manual(values = c("ACF" = "#56B4E9", "PCF" = "#E69F00")) +
    labs(
      title = country_name,
      x = "TB identification method",
      y = "Baseline Household Income (USD)"
    ) +
    theme_minimal(base_size = 13) +
    theme(
      legend.position = "none",
      plot.title = element_text(hjust = 0.5, size = 14, face = "bold")
    ) +
    ylim(0, 500)
}

# Generate plots
p_sa <- plot_income_by_country(hh_income_clean, "South Africa")
p_ls <- plot_income_by_country(hh_income_clean, "Lesotho")

# Combine with patchwork
combined_income_plot <- p_sa | p_ls
combined_income_plot

ggsave(file.path(RESULTS, "FS2.png"), combined_income_plot, width = 8, height = 10, dpi = 800)





#---------------------------------------
# CONSORT
#---------------------------------------
library(consort)
library(consort)

# Create a participant-level dummy dataset with the structure expected by consort
set.seed(123)
df <- data.frame(
  id = 1:(112 + 150 + 160),  # total participants
  group = c(rep("ACF TB+", 112),
            rep("PCF TB+", 150),
            rep("ACF TB-", 160))
)

# Add exclusions
df$excluded <- NA
df$excluded[df$group == "ACF TB+"][1:3] <- "Missing asset ownership data"
df$excluded[df$group == "PCF TB+"][1]   <- "Missing asset ownership data"
df$excluded[df$group == "ACF TB-"][1]   <- "Missing asset ownership data"

# Create a group variable for stratification
df$arm <- df$group  # rename for consistency

# Assign ID to analysis set if not excluded
df$mitt <- ifelse(is.na(df$excluded), df$id, NA)


# Generate the CONSORT diagram
g <- consort_plot(
  data = df,
  orders = c(id = "Assessed for eligibility",
             excluded = "Excluded",
             arm = "Group",
             mitt = "Final analysis"),
  side_box = "excluded",
  allocation = "arm",
  labels = c("1" = "Screening", "3" = "Final analysis"),
  cex = 0.8
)

plot(g)


# Plot the diagram
plot(g)


#




