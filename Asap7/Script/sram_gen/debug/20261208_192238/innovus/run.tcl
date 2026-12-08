setMultiCpuUsage -localCpu 8 -cpuPerRemoteHost 1 -remoteHost 0 -keepLicense true
setDistributeHost -local

source Default.globals
set init_design_uniquify 1
init_design

set_dont_touch [get_cells -hier *] true

setDesignMode -topRoutingLayer M5

floorPlan -site asap7sc7p5t -s 16.956 24.300 0.0 0.0 0.0 0.0

clearGlobalNets
globalNetConnect VDD -type pgpin -pin VDD -inst * -module {}
globalNetConnect VSS -type pgpin -pin VSS -inst * -module {}

addWellTap -cell TAPCELL_ASAP7_75t_R -cellInterval 16.956

createPhysicalPin clk -layer 5 -rect 7.842 12.000 7.866 12.300
createPhysicalPin ce_n -layer 5 -rect 7.938 12.000 7.962 12.300
createPhysicalPin we_n -layer 5 -rect 8.034 12.000 8.058 12.300
createPhysicalPin oe_n -layer 5 -rect 8.130 12.000 8.154 12.300
createPhysicalPin sdel[3] -layer 5 -rect 8.226 12.000 8.250 12.300
createPhysicalPin sdel[2] -layer 5 -rect 8.322 12.000 8.346 12.300
createPhysicalPin sdel[1] -layer 5 -rect 8.418 12.000 8.442 12.300
createPhysicalPin sdel[0] -layer 5 -rect 8.514 12.000 8.538 12.300
createPhysicalPin A[0] -layer 5 -rect 8.610 12.000 8.634 12.300
createPhysicalPin A[1] -layer 5 -rect 8.706 12.000 8.730 12.300
createPhysicalPin A[2] -layer 5 -rect 8.802 12.000 8.826 12.300
createPhysicalPin A[3] -layer 5 -rect 8.898 12.000 8.922 12.300
createPhysicalPin A[4] -layer 5 -rect 8.994 12.000 9.018 12.300
createPhysicalPin A[5] -layer 5 -rect 9.090 12.000 9.114 12.300
createPhysicalPin A[6] -layer 5 -rect 9.186 12.000 9.210 12.300
createPhysicalPin A[7] -layer 5 -rect 9.282 12.000 9.306 12.300
createPhysicalPin A[8] -layer 5 -rect 9.378 12.000 9.402 12.300
# WLT (Word Line Top) pins
createPhysicalPin wlt[0] -allowOutsideBoundary -layer 3 -rect 0.207 -0.150 0.225 24.450
createPhysicalPin wlt[1] -allowOutsideBoundary -layer 3 -rect 0.315 -0.150 0.333 24.450
createPhysicalPin wlt[2] -allowOutsideBoundary -layer 3 -rect 0.423 -0.150 0.441 24.450
createPhysicalPin wlt[3] -allowOutsideBoundary -layer 3 -rect 0.531 -0.150 0.549 24.450
createPhysicalPin wlt[4] -allowOutsideBoundary -layer 3 -rect 0.639 -0.150 0.657 24.450
createPhysicalPin wlt[5] -allowOutsideBoundary -layer 3 -rect 0.747 -0.150 0.765 24.450
createPhysicalPin wlt[6] -allowOutsideBoundary -layer 3 -rect 0.855 -0.150 0.873 24.450
createPhysicalPin wlt[7] -allowOutsideBoundary -layer 3 -rect 0.963 -0.150 0.981 24.450
createPhysicalPin wlt[8] -allowOutsideBoundary -layer 3 -rect 1.071 -0.150 1.089 24.450
createPhysicalPin wlt[9] -allowOutsideBoundary -layer 3 -rect 1.179 -0.150 1.197 24.450
createPhysicalPin wlt[10] -allowOutsideBoundary -layer 3 -rect 1.287 -0.150 1.305 24.450
createPhysicalPin wlt[11] -allowOutsideBoundary -layer 3 -rect 1.395 -0.150 1.413 24.450
createPhysicalPin wlt[12] -allowOutsideBoundary -layer 3 -rect 1.503 -0.150 1.521 24.450
createPhysicalPin wlt[13] -allowOutsideBoundary -layer 3 -rect 1.611 -0.150 1.629 24.450
createPhysicalPin wlt[14] -allowOutsideBoundary -layer 3 -rect 1.719 -0.150 1.737 24.450
createPhysicalPin wlt[15] -allowOutsideBoundary -layer 3 -rect 1.827 -0.150 1.845 24.450
createPhysicalPin wlt[16] -allowOutsideBoundary -layer 3 -rect 1.935 -0.150 1.953 24.450
createPhysicalPin wlt[17] -allowOutsideBoundary -layer 3 -rect 2.043 -0.150 2.061 24.450
createPhysicalPin wlt[18] -allowOutsideBoundary -layer 3 -rect 2.151 -0.150 2.169 24.450
createPhysicalPin wlt[19] -allowOutsideBoundary -layer 3 -rect 2.259 -0.150 2.277 24.450
createPhysicalPin wlt[20] -allowOutsideBoundary -layer 3 -rect 2.367 -0.150 2.385 24.450
createPhysicalPin wlt[21] -allowOutsideBoundary -layer 3 -rect 2.475 -0.150 2.493 24.450
createPhysicalPin wlt[22] -allowOutsideBoundary -layer 3 -rect 2.583 -0.150 2.601 24.450
createPhysicalPin wlt[23] -allowOutsideBoundary -layer 3 -rect 2.691 -0.150 2.709 24.450
createPhysicalPin wlt[24] -allowOutsideBoundary -layer 3 -rect 2.799 -0.150 2.817 24.450
createPhysicalPin wlt[25] -allowOutsideBoundary -layer 3 -rect 2.907 -0.150 2.925 24.450
createPhysicalPin wlt[26] -allowOutsideBoundary -layer 3 -rect 3.015 -0.150 3.033 24.450
createPhysicalPin wlt[27] -allowOutsideBoundary -layer 3 -rect 3.123 -0.150 3.141 24.450
createPhysicalPin wlt[28] -allowOutsideBoundary -layer 3 -rect 3.231 -0.150 3.249 24.450
createPhysicalPin wlt[29] -allowOutsideBoundary -layer 3 -rect 3.339 -0.150 3.357 24.450
createPhysicalPin wlt[30] -allowOutsideBoundary -layer 3 -rect 3.447 -0.150 3.465 24.450
createPhysicalPin wlt[31] -allowOutsideBoundary -layer 3 -rect 3.555 -0.150 3.573 24.450
createPhysicalPin wlt[32] -allowOutsideBoundary -layer 3 -rect 3.663 -0.150 3.681 24.450
createPhysicalPin wlt[33] -allowOutsideBoundary -layer 3 -rect 3.771 -0.150 3.789 24.450
createPhysicalPin wlt[34] -allowOutsideBoundary -layer 3 -rect 3.879 -0.150 3.897 24.450
createPhysicalPin wlt[35] -allowOutsideBoundary -layer 3 -rect 3.987 -0.150 4.005 24.450
createPhysicalPin wlt[36] -allowOutsideBoundary -layer 3 -rect 4.095 -0.150 4.113 24.450
createPhysicalPin wlt[37] -allowOutsideBoundary -layer 3 -rect 4.203 -0.150 4.221 24.450
createPhysicalPin wlt[38] -allowOutsideBoundary -layer 3 -rect 4.311 -0.150 4.329 24.450
createPhysicalPin wlt[39] -allowOutsideBoundary -layer 3 -rect 4.419 -0.150 4.437 24.450
createPhysicalPin wlt[40] -allowOutsideBoundary -layer 3 -rect 4.527 -0.150 4.545 24.450
createPhysicalPin wlt[41] -allowOutsideBoundary -layer 3 -rect 4.635 -0.150 4.653 24.450
createPhysicalPin wlt[42] -allowOutsideBoundary -layer 3 -rect 4.743 -0.150 4.761 24.450
createPhysicalPin wlt[43] -allowOutsideBoundary -layer 3 -rect 4.851 -0.150 4.869 24.450
createPhysicalPin wlt[44] -allowOutsideBoundary -layer 3 -rect 4.959 -0.150 4.977 24.450
createPhysicalPin wlt[45] -allowOutsideBoundary -layer 3 -rect 5.067 -0.150 5.085 24.450
createPhysicalPin wlt[46] -allowOutsideBoundary -layer 3 -rect 5.175 -0.150 5.193 24.450
createPhysicalPin wlt[47] -allowOutsideBoundary -layer 3 -rect 5.283 -0.150 5.301 24.450
createPhysicalPin wlt[48] -allowOutsideBoundary -layer 3 -rect 5.391 -0.150 5.409 24.450
createPhysicalPin wlt[49] -allowOutsideBoundary -layer 3 -rect 5.499 -0.150 5.517 24.450
createPhysicalPin wlt[50] -allowOutsideBoundary -layer 3 -rect 5.607 -0.150 5.625 24.450
createPhysicalPin wlt[51] -allowOutsideBoundary -layer 3 -rect 5.715 -0.150 5.733 24.450
createPhysicalPin wlt[52] -allowOutsideBoundary -layer 3 -rect 5.823 -0.150 5.841 24.450
createPhysicalPin wlt[53] -allowOutsideBoundary -layer 3 -rect 5.931 -0.150 5.949 24.450
createPhysicalPin wlt[54] -allowOutsideBoundary -layer 3 -rect 6.039 -0.150 6.057 24.450
createPhysicalPin wlt[55] -allowOutsideBoundary -layer 3 -rect 6.147 -0.150 6.165 24.450
createPhysicalPin wlt[56] -allowOutsideBoundary -layer 3 -rect 6.255 -0.150 6.273 24.450
createPhysicalPin wlt[57] -allowOutsideBoundary -layer 3 -rect 6.363 -0.150 6.381 24.450
createPhysicalPin wlt[58] -allowOutsideBoundary -layer 3 -rect 6.471 -0.150 6.489 24.450
createPhysicalPin wlt[59] -allowOutsideBoundary -layer 3 -rect 6.579 -0.150 6.597 24.450
createPhysicalPin wlt[60] -allowOutsideBoundary -layer 3 -rect 6.687 -0.150 6.705 24.450
createPhysicalPin wlt[61] -allowOutsideBoundary -layer 3 -rect 6.795 -0.150 6.813 24.450
createPhysicalPin wlt[62] -allowOutsideBoundary -layer 3 -rect 6.903 -0.150 6.921 24.450
createPhysicalPin wlt[63] -allowOutsideBoundary -layer 3 -rect 7.011 -0.150 7.029 24.450

# blprechtn pin
createPhysicalPin blprechtn[0] -allowOutsideBoundary -layer 3 -rect 7.332 -0.150 7.350 24.450

# yseltn pins
createPhysicalPin yseltn[0] -allowOutsideBoundary -layer 3 -rect 7.404 -0.150 7.422 24.450
createPhysicalPin yseltn[1] -allowOutsideBoundary -layer 3 -rect 7.440 -0.150 7.458 24.450
createPhysicalPin yseltn[2] -allowOutsideBoundary -layer 3 -rect 7.476 -0.150 7.494 24.450
createPhysicalPin yseltn[3] -allowOutsideBoundary -layer 3 -rect 7.512 -0.150 7.530 24.450

# yselt pins
createPhysicalPin yselt[0] -allowOutsideBoundary -layer 3 -rect 7.548 -0.150 7.566 24.450
createPhysicalPin yselt[1] -allowOutsideBoundary -layer 3 -rect 7.584 -0.150 7.602 24.450
createPhysicalPin yselt[2] -allowOutsideBoundary -layer 3 -rect 7.620 -0.150 7.638 24.450
createPhysicalPin yselt[3] -allowOutsideBoundary -layer 3 -rect 7.656 -0.150 7.674 24.450
# Control signal pins
createPhysicalPin wrena[0] -allowOutsideBoundary -layer 3 -rect 7.929 -0.150 7.947 24.450
createPhysicalPin saprechn[0] -allowOutsideBoundary -layer 3 -rect 8.001 -0.150 8.019 24.450
createPhysicalPin sae[0] -allowOutsideBoundary -layer 3 -rect 8.037 -0.150 8.055 24.450
createPhysicalPin wrenan[0] -allowOutsideBoundary -layer 3 -rect 8.073 -0.150 8.091 24.450
createPhysicalPin oeb_out[0] -allowOutsideBoundary -layer 3 -rect 8.908 -0.150 8.926 24.450
createPhysicalPin oe_out[0] -allowOutsideBoundary -layer 3 -rect 9.129 -0.150 9.147 24.450

# Address pins


# yselb pins
createPhysicalPin yselb[0] -allowOutsideBoundary -layer 3 -rect 9.282 -0.150 9.300 24.450
createPhysicalPin yselb[1] -allowOutsideBoundary -layer 3 -rect 9.318 -0.150 9.336 24.450
createPhysicalPin yselb[2] -allowOutsideBoundary -layer 3 -rect 9.354 -0.150 9.372 24.450
createPhysicalPin yselb[3] -allowOutsideBoundary -layer 3 -rect 9.390 -0.150 9.408 24.450

# yselbn pins
createPhysicalPin yselbn[0] -allowOutsideBoundary -layer 3 -rect 9.426 -0.150 9.444 24.450
createPhysicalPin yselbn[1] -allowOutsideBoundary -layer 3 -rect 9.462 -0.150 9.480 24.450
createPhysicalPin yselbn[2] -allowOutsideBoundary -layer 3 -rect 9.498 -0.150 9.516 24.450
createPhysicalPin yselbn[3] -allowOutsideBoundary -layer 3 -rect 9.534 -0.150 9.552 24.450

# blprechbn pin
createPhysicalPin blprechbn[0] -allowOutsideBoundary -layer 3 -rect 9.606 -0.150 9.624 24.450
# WLB (Word Line Bottom) pins
createPhysicalPin wlb[0] -allowOutsideBoundary -layer 3 -rect 9.927 -0.150 9.945 24.450
createPhysicalPin wlb[1] -allowOutsideBoundary -layer 3 -rect 10.035 -0.150 10.053 24.450
createPhysicalPin wlb[2] -allowOutsideBoundary -layer 3 -rect 10.143 -0.150 10.161 24.450
createPhysicalPin wlb[3] -allowOutsideBoundary -layer 3 -rect 10.251 -0.150 10.269 24.450
createPhysicalPin wlb[4] -allowOutsideBoundary -layer 3 -rect 10.359 -0.150 10.377 24.450
createPhysicalPin wlb[5] -allowOutsideBoundary -layer 3 -rect 10.467 -0.150 10.485 24.450
createPhysicalPin wlb[6] -allowOutsideBoundary -layer 3 -rect 10.575 -0.150 10.593 24.450
createPhysicalPin wlb[7] -allowOutsideBoundary -layer 3 -rect 10.683 -0.150 10.701 24.450
createPhysicalPin wlb[8] -allowOutsideBoundary -layer 3 -rect 10.791 -0.150 10.809 24.450
createPhysicalPin wlb[9] -allowOutsideBoundary -layer 3 -rect 10.899 -0.150 10.917 24.450
createPhysicalPin wlb[10] -allowOutsideBoundary -layer 3 -rect 11.007 -0.150 11.025 24.450
createPhysicalPin wlb[11] -allowOutsideBoundary -layer 3 -rect 11.115 -0.150 11.133 24.450
createPhysicalPin wlb[12] -allowOutsideBoundary -layer 3 -rect 11.223 -0.150 11.241 24.450
createPhysicalPin wlb[13] -allowOutsideBoundary -layer 3 -rect 11.331 -0.150 11.349 24.450
createPhysicalPin wlb[14] -allowOutsideBoundary -layer 3 -rect 11.439 -0.150 11.457 24.450
createPhysicalPin wlb[15] -allowOutsideBoundary -layer 3 -rect 11.547 -0.150 11.565 24.450
createPhysicalPin wlb[16] -allowOutsideBoundary -layer 3 -rect 11.655 -0.150 11.673 24.450
createPhysicalPin wlb[17] -allowOutsideBoundary -layer 3 -rect 11.763 -0.150 11.781 24.450
createPhysicalPin wlb[18] -allowOutsideBoundary -layer 3 -rect 11.871 -0.150 11.889 24.450
createPhysicalPin wlb[19] -allowOutsideBoundary -layer 3 -rect 11.979 -0.150 11.997 24.450
createPhysicalPin wlb[20] -allowOutsideBoundary -layer 3 -rect 12.087 -0.150 12.105 24.450
createPhysicalPin wlb[21] -allowOutsideBoundary -layer 3 -rect 12.195 -0.150 12.213 24.450
createPhysicalPin wlb[22] -allowOutsideBoundary -layer 3 -rect 12.303 -0.150 12.321 24.450
createPhysicalPin wlb[23] -allowOutsideBoundary -layer 3 -rect 12.411 -0.150 12.429 24.450
createPhysicalPin wlb[24] -allowOutsideBoundary -layer 3 -rect 12.519 -0.150 12.537 24.450
createPhysicalPin wlb[25] -allowOutsideBoundary -layer 3 -rect 12.627 -0.150 12.645 24.450
createPhysicalPin wlb[26] -allowOutsideBoundary -layer 3 -rect 12.735 -0.150 12.753 24.450
createPhysicalPin wlb[27] -allowOutsideBoundary -layer 3 -rect 12.843 -0.150 12.861 24.450
createPhysicalPin wlb[28] -allowOutsideBoundary -layer 3 -rect 12.951 -0.150 12.969 24.450
createPhysicalPin wlb[29] -allowOutsideBoundary -layer 3 -rect 13.059 -0.150 13.077 24.450
createPhysicalPin wlb[30] -allowOutsideBoundary -layer 3 -rect 13.167 -0.150 13.185 24.450
createPhysicalPin wlb[31] -allowOutsideBoundary -layer 3 -rect 13.275 -0.150 13.293 24.450
createPhysicalPin wlb[32] -allowOutsideBoundary -layer 3 -rect 13.383 -0.150 13.401 24.450
createPhysicalPin wlb[33] -allowOutsideBoundary -layer 3 -rect 13.491 -0.150 13.509 24.450
createPhysicalPin wlb[34] -allowOutsideBoundary -layer 3 -rect 13.599 -0.150 13.617 24.450
createPhysicalPin wlb[35] -allowOutsideBoundary -layer 3 -rect 13.707 -0.150 13.725 24.450
createPhysicalPin wlb[36] -allowOutsideBoundary -layer 3 -rect 13.815 -0.150 13.833 24.450
createPhysicalPin wlb[37] -allowOutsideBoundary -layer 3 -rect 13.923 -0.150 13.941 24.450
createPhysicalPin wlb[38] -allowOutsideBoundary -layer 3 -rect 14.031 -0.150 14.049 24.450
createPhysicalPin wlb[39] -allowOutsideBoundary -layer 3 -rect 14.139 -0.150 14.157 24.450
createPhysicalPin wlb[40] -allowOutsideBoundary -layer 3 -rect 14.247 -0.150 14.265 24.450
createPhysicalPin wlb[41] -allowOutsideBoundary -layer 3 -rect 14.355 -0.150 14.373 24.450
createPhysicalPin wlb[42] -allowOutsideBoundary -layer 3 -rect 14.463 -0.150 14.481 24.450
createPhysicalPin wlb[43] -allowOutsideBoundary -layer 3 -rect 14.571 -0.150 14.589 24.450
createPhysicalPin wlb[44] -allowOutsideBoundary -layer 3 -rect 14.679 -0.150 14.697 24.450
createPhysicalPin wlb[45] -allowOutsideBoundary -layer 3 -rect 14.787 -0.150 14.805 24.450
createPhysicalPin wlb[46] -allowOutsideBoundary -layer 3 -rect 14.895 -0.150 14.913 24.450
createPhysicalPin wlb[47] -allowOutsideBoundary -layer 3 -rect 15.003 -0.150 15.021 24.450
createPhysicalPin wlb[48] -allowOutsideBoundary -layer 3 -rect 15.111 -0.150 15.129 24.450
createPhysicalPin wlb[49] -allowOutsideBoundary -layer 3 -rect 15.219 -0.150 15.237 24.450
createPhysicalPin wlb[50] -allowOutsideBoundary -layer 3 -rect 15.327 -0.150 15.345 24.450
createPhysicalPin wlb[51] -allowOutsideBoundary -layer 3 -rect 15.435 -0.150 15.453 24.450
createPhysicalPin wlb[52] -allowOutsideBoundary -layer 3 -rect 15.543 -0.150 15.561 24.450
createPhysicalPin wlb[53] -allowOutsideBoundary -layer 3 -rect 15.651 -0.150 15.669 24.450
createPhysicalPin wlb[54] -allowOutsideBoundary -layer 3 -rect 15.759 -0.150 15.777 24.450
createPhysicalPin wlb[55] -allowOutsideBoundary -layer 3 -rect 15.867 -0.150 15.885 24.450
createPhysicalPin wlb[56] -allowOutsideBoundary -layer 3 -rect 15.975 -0.150 15.993 24.450
createPhysicalPin wlb[57] -allowOutsideBoundary -layer 3 -rect 16.083 -0.150 16.101 24.450
createPhysicalPin wlb[58] -allowOutsideBoundary -layer 3 -rect 16.191 -0.150 16.209 24.450
createPhysicalPin wlb[59] -allowOutsideBoundary -layer 3 -rect 16.299 -0.150 16.317 24.450
createPhysicalPin wlb[60] -allowOutsideBoundary -layer 3 -rect 16.407 -0.150 16.425 24.450
createPhysicalPin wlb[61] -allowOutsideBoundary -layer 3 -rect 16.515 -0.150 16.533 24.450
createPhysicalPin wlb[62] -allowOutsideBoundary -layer 3 -rect 16.623 -0.150 16.641 24.450
createPhysicalPin wlb[63] -allowOutsideBoundary -layer 3 -rect 16.731 -0.150 16.749 24.450

# Power pins
createPGPin VDD -geom M3 0.063 -0.150 0.081 24.450
add_shape -net VDD -layer M3 -rect {0.063 -0.150 0.081 24.450} -shape STRIPE
add_shape -net VDD -layer M3 -rect {7.173 -0.150 7.191 24.450} -shape STRIPE
add_shape -net VDD -layer M3 -rect {7.821 -0.150 7.911 24.450} -shape STRIPE
add_shape -net VDD -layer M3 -rect {9.765 -0.150 9.783 24.450} -shape STRIPE
add_shape -net VDD -layer M3 -rect {16.875 -0.150 16.893 24.450} -shape STRIPE

createPGPin VSS -geom M3 0.099 -0.150 0.117 24.450
add_shape -net VSS -layer M3 -rect {0.099 -0.150 0.117 24.450} -shape STRIPE
add_shape -net VSS -layer M3 -rect {7.119 -0.150 7.137 24.450} -shape STRIPE
add_shape -net VSS -layer M3 -rect {7.965 -0.150 7.983 24.450} -shape STRIPE
add_shape -net VSS -layer M3 -rect {8.361 -0.150 8.387 24.450} -shape STRIPE
add_shape -net VSS -layer M3 -rect {9.819 -0.150 9.837 24.450} -shape STRIPE
add_shape -net VSS -layer M3 -rect {16.839 -0.150 16.857 24.450} -shape STRIPE

# Define V2 vias for different stripe widths
add_via_definition -name V2_W18 -cut_layer V2 -cut_rects {{-0.009 -0.009 0.009 0.009}} -bottom_layer M2 -bottom_rects {{-0.014 -0.009 0.014 0.009}} -top_layer M3 -top_rects {{-0.009 -0.009 0.009 0.009}}
add_via_definition -name V2_W90 -cut_layer V2 -cut_rects {{-0.045 -0.009 0.045 0.009}} -bottom_layer M2 -bottom_rects {{-0.050 -0.009 0.050 0.009}} -top_layer M3 -top_rects {{-0.045 -0.009 0.045 0.009}}
add_via_definition -name V2_W26 -cut_layer V2 -cut_rects {{-0.013 -0.009 0.013 0.009}} -bottom_layer M2 -bottom_rects {{-0.018 -0.009 0.018 0.009}} -top_layer M3 -top_rects {{-0.013 -0.009 0.013 0.009}}

# V2 vias on power stripes
add_via -net VDD -pt {0.072 0.000} -via V2_W18
add_via -net VDD -pt {0.072 0.540} -via V2_W18
add_via -net VDD -pt {0.072 1.080} -via V2_W18
add_via -net VDD -pt {0.072 1.620} -via V2_W18
add_via -net VDD -pt {0.072 2.160} -via V2_W18
add_via -net VDD -pt {0.072 2.700} -via V2_W18
add_via -net VDD -pt {0.072 3.240} -via V2_W18
add_via -net VDD -pt {0.072 3.780} -via V2_W18
add_via -net VDD -pt {0.072 4.320} -via V2_W18
add_via -net VDD -pt {0.072 4.860} -via V2_W18
add_via -net VDD -pt {0.072 5.400} -via V2_W18
add_via -net VDD -pt {0.072 5.940} -via V2_W18
add_via -net VDD -pt {0.072 6.480} -via V2_W18
add_via -net VDD -pt {0.072 7.020} -via V2_W18
add_via -net VDD -pt {0.072 7.560} -via V2_W18
add_via -net VDD -pt {0.072 8.100} -via V2_W18
add_via -net VDD -pt {0.072 8.640} -via V2_W18
add_via -net VDD -pt {0.072 9.180} -via V2_W18
add_via -net VDD -pt {0.072 9.720} -via V2_W18
add_via -net VDD -pt {0.072 10.260} -via V2_W18
add_via -net VDD -pt {0.072 10.800} -via V2_W18
add_via -net VDD -pt {0.072 11.340} -via V2_W18
add_via -net VDD -pt {0.072 11.880} -via V2_W18
add_via -net VDD -pt {0.072 12.420} -via V2_W18
add_via -net VDD -pt {0.072 12.960} -via V2_W18
add_via -net VDD -pt {0.072 13.500} -via V2_W18
add_via -net VDD -pt {0.072 14.040} -via V2_W18
add_via -net VDD -pt {0.072 14.580} -via V2_W18
add_via -net VDD -pt {0.072 15.120} -via V2_W18
add_via -net VDD -pt {0.072 15.660} -via V2_W18
add_via -net VDD -pt {0.072 16.200} -via V2_W18
add_via -net VDD -pt {0.072 16.740} -via V2_W18
add_via -net VDD -pt {0.072 17.280} -via V2_W18
add_via -net VDD -pt {0.072 17.820} -via V2_W18
add_via -net VDD -pt {0.072 18.360} -via V2_W18
add_via -net VDD -pt {0.072 18.900} -via V2_W18
add_via -net VDD -pt {0.072 19.440} -via V2_W18
add_via -net VDD -pt {0.072 19.980} -via V2_W18
add_via -net VDD -pt {0.072 20.520} -via V2_W18
add_via -net VDD -pt {0.072 21.060} -via V2_W18
add_via -net VDD -pt {0.072 21.600} -via V2_W18
add_via -net VDD -pt {0.072 22.140} -via V2_W18
add_via -net VDD -pt {0.072 22.680} -via V2_W18
add_via -net VDD -pt {0.072 23.220} -via V2_W18
add_via -net VDD -pt {0.072 23.760} -via V2_W18
add_via -net VDD -pt {0.072 24.300} -via V2_W18
add_via -net VDD -pt {7.182 0.000} -via V2_W18
add_via -net VDD -pt {7.182 0.540} -via V2_W18
add_via -net VDD -pt {7.182 1.080} -via V2_W18
add_via -net VDD -pt {7.182 1.620} -via V2_W18
add_via -net VDD -pt {7.182 2.160} -via V2_W18
add_via -net VDD -pt {7.182 2.700} -via V2_W18
add_via -net VDD -pt {7.182 3.240} -via V2_W18
add_via -net VDD -pt {7.182 3.780} -via V2_W18
add_via -net VDD -pt {7.182 4.320} -via V2_W18
add_via -net VDD -pt {7.182 4.860} -via V2_W18
add_via -net VDD -pt {7.182 5.400} -via V2_W18
add_via -net VDD -pt {7.182 5.940} -via V2_W18
add_via -net VDD -pt {7.182 6.480} -via V2_W18
add_via -net VDD -pt {7.182 7.020} -via V2_W18
add_via -net VDD -pt {7.182 7.560} -via V2_W18
add_via -net VDD -pt {7.182 8.100} -via V2_W18
add_via -net VDD -pt {7.182 8.640} -via V2_W18
add_via -net VDD -pt {7.182 9.180} -via V2_W18
add_via -net VDD -pt {7.182 9.720} -via V2_W18
add_via -net VDD -pt {7.182 10.260} -via V2_W18
add_via -net VDD -pt {7.182 10.800} -via V2_W18
add_via -net VDD -pt {7.182 11.340} -via V2_W18
add_via -net VDD -pt {7.182 11.880} -via V2_W18
add_via -net VDD -pt {7.182 12.420} -via V2_W18
add_via -net VDD -pt {7.182 12.960} -via V2_W18
add_via -net VDD -pt {7.182 13.500} -via V2_W18
add_via -net VDD -pt {7.182 14.040} -via V2_W18
add_via -net VDD -pt {7.182 14.580} -via V2_W18
add_via -net VDD -pt {7.182 15.120} -via V2_W18
add_via -net VDD -pt {7.182 15.660} -via V2_W18
add_via -net VDD -pt {7.182 16.200} -via V2_W18
add_via -net VDD -pt {7.182 16.740} -via V2_W18
add_via -net VDD -pt {7.182 17.280} -via V2_W18
add_via -net VDD -pt {7.182 17.820} -via V2_W18
add_via -net VDD -pt {7.182 18.360} -via V2_W18
add_via -net VDD -pt {7.182 18.900} -via V2_W18
add_via -net VDD -pt {7.182 19.440} -via V2_W18
add_via -net VDD -pt {7.182 19.980} -via V2_W18
add_via -net VDD -pt {7.182 20.520} -via V2_W18
add_via -net VDD -pt {7.182 21.060} -via V2_W18
add_via -net VDD -pt {7.182 21.600} -via V2_W18
add_via -net VDD -pt {7.182 22.140} -via V2_W18
add_via -net VDD -pt {7.182 22.680} -via V2_W18
add_via -net VDD -pt {7.182 23.220} -via V2_W18
add_via -net VDD -pt {7.182 23.760} -via V2_W18
add_via -net VDD -pt {7.182 24.300} -via V2_W18
add_via -net VDD -pt {7.866 0.000} -via V2_W90
add_via -net VDD -pt {7.866 0.540} -via V2_W90
add_via -net VDD -pt {7.866 1.080} -via V2_W90
add_via -net VDD -pt {7.866 1.620} -via V2_W90
add_via -net VDD -pt {7.866 2.160} -via V2_W90
add_via -net VDD -pt {7.866 2.700} -via V2_W90
add_via -net VDD -pt {7.866 3.240} -via V2_W90
add_via -net VDD -pt {7.866 3.780} -via V2_W90
add_via -net VDD -pt {7.866 4.320} -via V2_W90
add_via -net VDD -pt {7.866 4.860} -via V2_W90
add_via -net VDD -pt {7.866 5.400} -via V2_W90
add_via -net VDD -pt {7.866 5.940} -via V2_W90
add_via -net VDD -pt {7.866 6.480} -via V2_W90
add_via -net VDD -pt {7.866 7.020} -via V2_W90
add_via -net VDD -pt {7.866 7.560} -via V2_W90
add_via -net VDD -pt {7.866 8.100} -via V2_W90
add_via -net VDD -pt {7.866 8.640} -via V2_W90
add_via -net VDD -pt {7.866 9.180} -via V2_W90
add_via -net VDD -pt {7.866 9.720} -via V2_W90
add_via -net VDD -pt {7.866 10.260} -via V2_W90
add_via -net VDD -pt {7.866 10.800} -via V2_W90
add_via -net VDD -pt {7.866 11.340} -via V2_W90
add_via -net VDD -pt {7.866 11.880} -via V2_W90
add_via -net VDD -pt {7.866 12.420} -via V2_W90
add_via -net VDD -pt {7.866 12.960} -via V2_W90
add_via -net VDD -pt {7.866 13.500} -via V2_W90
add_via -net VDD -pt {7.866 14.040} -via V2_W90
add_via -net VDD -pt {7.866 14.580} -via V2_W90
add_via -net VDD -pt {7.866 15.120} -via V2_W90
add_via -net VDD -pt {7.866 15.660} -via V2_W90
add_via -net VDD -pt {7.866 16.200} -via V2_W90
add_via -net VDD -pt {7.866 16.740} -via V2_W90
add_via -net VDD -pt {7.866 17.280} -via V2_W90
add_via -net VDD -pt {7.866 17.820} -via V2_W90
add_via -net VDD -pt {7.866 18.360} -via V2_W90
add_via -net VDD -pt {7.866 18.900} -via V2_W90
add_via -net VDD -pt {7.866 19.440} -via V2_W90
add_via -net VDD -pt {7.866 19.980} -via V2_W90
add_via -net VDD -pt {7.866 20.520} -via V2_W90
add_via -net VDD -pt {7.866 21.060} -via V2_W90
add_via -net VDD -pt {7.866 21.600} -via V2_W90
add_via -net VDD -pt {7.866 22.140} -via V2_W90
add_via -net VDD -pt {7.866 22.680} -via V2_W90
add_via -net VDD -pt {7.866 23.220} -via V2_W90
add_via -net VDD -pt {7.866 23.760} -via V2_W90
add_via -net VDD -pt {7.866 24.300} -via V2_W90
add_via -net VDD -pt {9.774 0.000} -via V2_W18
add_via -net VDD -pt {9.774 0.540} -via V2_W18
add_via -net VDD -pt {9.774 1.080} -via V2_W18
add_via -net VDD -pt {9.774 1.620} -via V2_W18
add_via -net VDD -pt {9.774 2.160} -via V2_W18
add_via -net VDD -pt {9.774 2.700} -via V2_W18
add_via -net VDD -pt {9.774 3.240} -via V2_W18
add_via -net VDD -pt {9.774 3.780} -via V2_W18
add_via -net VDD -pt {9.774 4.320} -via V2_W18
add_via -net VDD -pt {9.774 4.860} -via V2_W18
add_via -net VDD -pt {9.774 5.400} -via V2_W18
add_via -net VDD -pt {9.774 5.940} -via V2_W18
add_via -net VDD -pt {9.774 6.480} -via V2_W18
add_via -net VDD -pt {9.774 7.020} -via V2_W18
add_via -net VDD -pt {9.774 7.560} -via V2_W18
add_via -net VDD -pt {9.774 8.100} -via V2_W18
add_via -net VDD -pt {9.774 8.640} -via V2_W18
add_via -net VDD -pt {9.774 9.180} -via V2_W18
add_via -net VDD -pt {9.774 9.720} -via V2_W18
add_via -net VDD -pt {9.774 10.260} -via V2_W18
add_via -net VDD -pt {9.774 10.800} -via V2_W18
add_via -net VDD -pt {9.774 11.340} -via V2_W18
add_via -net VDD -pt {9.774 11.880} -via V2_W18
add_via -net VDD -pt {9.774 12.420} -via V2_W18
add_via -net VDD -pt {9.774 12.960} -via V2_W18
add_via -net VDD -pt {9.774 13.500} -via V2_W18
add_via -net VDD -pt {9.774 14.040} -via V2_W18
add_via -net VDD -pt {9.774 14.580} -via V2_W18
add_via -net VDD -pt {9.774 15.120} -via V2_W18
add_via -net VDD -pt {9.774 15.660} -via V2_W18
add_via -net VDD -pt {9.774 16.200} -via V2_W18
add_via -net VDD -pt {9.774 16.740} -via V2_W18
add_via -net VDD -pt {9.774 17.280} -via V2_W18
add_via -net VDD -pt {9.774 17.820} -via V2_W18
add_via -net VDD -pt {9.774 18.360} -via V2_W18
add_via -net VDD -pt {9.774 18.900} -via V2_W18
add_via -net VDD -pt {9.774 19.440} -via V2_W18
add_via -net VDD -pt {9.774 19.980} -via V2_W18
add_via -net VDD -pt {9.774 20.520} -via V2_W18
add_via -net VDD -pt {9.774 21.060} -via V2_W18
add_via -net VDD -pt {9.774 21.600} -via V2_W18
add_via -net VDD -pt {9.774 22.140} -via V2_W18
add_via -net VDD -pt {9.774 22.680} -via V2_W18
add_via -net VDD -pt {9.774 23.220} -via V2_W18
add_via -net VDD -pt {9.774 23.760} -via V2_W18
add_via -net VDD -pt {9.774 24.300} -via V2_W18
add_via -net VDD -pt {16.884 0.000} -via V2_W18
add_via -net VDD -pt {16.884 0.540} -via V2_W18
add_via -net VDD -pt {16.884 1.080} -via V2_W18
add_via -net VDD -pt {16.884 1.620} -via V2_W18
add_via -net VDD -pt {16.884 2.160} -via V2_W18
add_via -net VDD -pt {16.884 2.700} -via V2_W18
add_via -net VDD -pt {16.884 3.240} -via V2_W18
add_via -net VDD -pt {16.884 3.780} -via V2_W18
add_via -net VDD -pt {16.884 4.320} -via V2_W18
add_via -net VDD -pt {16.884 4.860} -via V2_W18
add_via -net VDD -pt {16.884 5.400} -via V2_W18
add_via -net VDD -pt {16.884 5.940} -via V2_W18
add_via -net VDD -pt {16.884 6.480} -via V2_W18
add_via -net VDD -pt {16.884 7.020} -via V2_W18
add_via -net VDD -pt {16.884 7.560} -via V2_W18
add_via -net VDD -pt {16.884 8.100} -via V2_W18
add_via -net VDD -pt {16.884 8.640} -via V2_W18
add_via -net VDD -pt {16.884 9.180} -via V2_W18
add_via -net VDD -pt {16.884 9.720} -via V2_W18
add_via -net VDD -pt {16.884 10.260} -via V2_W18
add_via -net VDD -pt {16.884 10.800} -via V2_W18
add_via -net VDD -pt {16.884 11.340} -via V2_W18
add_via -net VDD -pt {16.884 11.880} -via V2_W18
add_via -net VDD -pt {16.884 12.420} -via V2_W18
add_via -net VDD -pt {16.884 12.960} -via V2_W18
add_via -net VDD -pt {16.884 13.500} -via V2_W18
add_via -net VDD -pt {16.884 14.040} -via V2_W18
add_via -net VDD -pt {16.884 14.580} -via V2_W18
add_via -net VDD -pt {16.884 15.120} -via V2_W18
add_via -net VDD -pt {16.884 15.660} -via V2_W18
add_via -net VDD -pt {16.884 16.200} -via V2_W18
add_via -net VDD -pt {16.884 16.740} -via V2_W18
add_via -net VDD -pt {16.884 17.280} -via V2_W18
add_via -net VDD -pt {16.884 17.820} -via V2_W18
add_via -net VDD -pt {16.884 18.360} -via V2_W18
add_via -net VDD -pt {16.884 18.900} -via V2_W18
add_via -net VDD -pt {16.884 19.440} -via V2_W18
add_via -net VDD -pt {16.884 19.980} -via V2_W18
add_via -net VDD -pt {16.884 20.520} -via V2_W18
add_via -net VDD -pt {16.884 21.060} -via V2_W18
add_via -net VDD -pt {16.884 21.600} -via V2_W18
add_via -net VDD -pt {16.884 22.140} -via V2_W18
add_via -net VDD -pt {16.884 22.680} -via V2_W18
add_via -net VDD -pt {16.884 23.220} -via V2_W18
add_via -net VDD -pt {16.884 23.760} -via V2_W18
add_via -net VDD -pt {16.884 24.300} -via V2_W18
add_via -net VSS -pt {0.108 0.270} -via V2_W18
add_via -net VSS -pt {0.108 0.810} -via V2_W18
add_via -net VSS -pt {0.108 1.350} -via V2_W18
add_via -net VSS -pt {0.108 1.890} -via V2_W18
add_via -net VSS -pt {0.108 2.430} -via V2_W18
add_via -net VSS -pt {0.108 2.970} -via V2_W18
add_via -net VSS -pt {0.108 3.510} -via V2_W18
add_via -net VSS -pt {0.108 4.050} -via V2_W18
add_via -net VSS -pt {0.108 4.590} -via V2_W18
add_via -net VSS -pt {0.108 5.130} -via V2_W18
add_via -net VSS -pt {0.108 5.670} -via V2_W18
add_via -net VSS -pt {0.108 6.210} -via V2_W18
add_via -net VSS -pt {0.108 6.750} -via V2_W18
add_via -net VSS -pt {0.108 7.290} -via V2_W18
add_via -net VSS -pt {0.108 7.830} -via V2_W18
add_via -net VSS -pt {0.108 8.370} -via V2_W18
add_via -net VSS -pt {0.108 8.910} -via V2_W18
add_via -net VSS -pt {0.108 9.450} -via V2_W18
add_via -net VSS -pt {0.108 9.990} -via V2_W18
add_via -net VSS -pt {0.108 10.530} -via V2_W18
add_via -net VSS -pt {0.108 11.070} -via V2_W18
add_via -net VSS -pt {0.108 11.610} -via V2_W18
add_via -net VSS -pt {0.108 12.150} -via V2_W18
add_via -net VSS -pt {0.108 12.690} -via V2_W18
add_via -net VSS -pt {0.108 13.230} -via V2_W18
add_via -net VSS -pt {0.108 13.770} -via V2_W18
add_via -net VSS -pt {0.108 14.310} -via V2_W18
add_via -net VSS -pt {0.108 14.850} -via V2_W18
add_via -net VSS -pt {0.108 15.390} -via V2_W18
add_via -net VSS -pt {0.108 15.930} -via V2_W18
add_via -net VSS -pt {0.108 16.470} -via V2_W18
add_via -net VSS -pt {0.108 17.010} -via V2_W18
add_via -net VSS -pt {0.108 17.550} -via V2_W18
add_via -net VSS -pt {0.108 18.090} -via V2_W18
add_via -net VSS -pt {0.108 18.630} -via V2_W18
add_via -net VSS -pt {0.108 19.170} -via V2_W18
add_via -net VSS -pt {0.108 19.710} -via V2_W18
add_via -net VSS -pt {0.108 20.250} -via V2_W18
add_via -net VSS -pt {0.108 20.790} -via V2_W18
add_via -net VSS -pt {0.108 21.330} -via V2_W18
add_via -net VSS -pt {0.108 21.870} -via V2_W18
add_via -net VSS -pt {0.108 22.410} -via V2_W18
add_via -net VSS -pt {0.108 22.950} -via V2_W18
add_via -net VSS -pt {0.108 23.490} -via V2_W18
add_via -net VSS -pt {0.108 24.030} -via V2_W18
add_via -net VSS -pt {7.128 0.270} -via V2_W18
add_via -net VSS -pt {7.128 0.810} -via V2_W18
add_via -net VSS -pt {7.128 1.350} -via V2_W18
add_via -net VSS -pt {7.128 1.890} -via V2_W18
add_via -net VSS -pt {7.128 2.430} -via V2_W18
add_via -net VSS -pt {7.128 2.970} -via V2_W18
add_via -net VSS -pt {7.128 3.510} -via V2_W18
add_via -net VSS -pt {7.128 4.050} -via V2_W18
add_via -net VSS -pt {7.128 4.590} -via V2_W18
add_via -net VSS -pt {7.128 5.130} -via V2_W18
add_via -net VSS -pt {7.128 5.670} -via V2_W18
add_via -net VSS -pt {7.128 6.210} -via V2_W18
add_via -net VSS -pt {7.128 6.750} -via V2_W18
add_via -net VSS -pt {7.128 7.290} -via V2_W18
add_via -net VSS -pt {7.128 7.830} -via V2_W18
add_via -net VSS -pt {7.128 8.370} -via V2_W18
add_via -net VSS -pt {7.128 8.910} -via V2_W18
add_via -net VSS -pt {7.128 9.450} -via V2_W18
add_via -net VSS -pt {7.128 9.990} -via V2_W18
add_via -net VSS -pt {7.128 10.530} -via V2_W18
add_via -net VSS -pt {7.128 11.070} -via V2_W18
add_via -net VSS -pt {7.128 11.610} -via V2_W18
add_via -net VSS -pt {7.128 12.150} -via V2_W18
add_via -net VSS -pt {7.128 12.690} -via V2_W18
add_via -net VSS -pt {7.128 13.230} -via V2_W18
add_via -net VSS -pt {7.128 13.770} -via V2_W18
add_via -net VSS -pt {7.128 14.310} -via V2_W18
add_via -net VSS -pt {7.128 14.850} -via V2_W18
add_via -net VSS -pt {7.128 15.390} -via V2_W18
add_via -net VSS -pt {7.128 15.930} -via V2_W18
add_via -net VSS -pt {7.128 16.470} -via V2_W18
add_via -net VSS -pt {7.128 17.010} -via V2_W18
add_via -net VSS -pt {7.128 17.550} -via V2_W18
add_via -net VSS -pt {7.128 18.090} -via V2_W18
add_via -net VSS -pt {7.128 18.630} -via V2_W18
add_via -net VSS -pt {7.128 19.170} -via V2_W18
add_via -net VSS -pt {7.128 19.710} -via V2_W18
add_via -net VSS -pt {7.128 20.250} -via V2_W18
add_via -net VSS -pt {7.128 20.790} -via V2_W18
add_via -net VSS -pt {7.128 21.330} -via V2_W18
add_via -net VSS -pt {7.128 21.870} -via V2_W18
add_via -net VSS -pt {7.128 22.410} -via V2_W18
add_via -net VSS -pt {7.128 22.950} -via V2_W18
add_via -net VSS -pt {7.128 23.490} -via V2_W18
add_via -net VSS -pt {7.128 24.030} -via V2_W18
add_via -net VSS -pt {7.974 0.270} -via V2_W18
add_via -net VSS -pt {7.974 0.810} -via V2_W18
add_via -net VSS -pt {7.974 1.350} -via V2_W18
add_via -net VSS -pt {7.974 1.890} -via V2_W18
add_via -net VSS -pt {7.974 2.430} -via V2_W18
add_via -net VSS -pt {7.974 2.970} -via V2_W18
add_via -net VSS -pt {7.974 3.510} -via V2_W18
add_via -net VSS -pt {7.974 4.050} -via V2_W18
add_via -net VSS -pt {7.974 4.590} -via V2_W18
add_via -net VSS -pt {7.974 5.130} -via V2_W18
add_via -net VSS -pt {7.974 5.670} -via V2_W18
add_via -net VSS -pt {7.974 6.210} -via V2_W18
add_via -net VSS -pt {7.974 6.750} -via V2_W18
add_via -net VSS -pt {7.974 7.290} -via V2_W18
add_via -net VSS -pt {7.974 7.830} -via V2_W18
add_via -net VSS -pt {7.974 8.370} -via V2_W18
add_via -net VSS -pt {7.974 8.910} -via V2_W18
add_via -net VSS -pt {7.974 9.450} -via V2_W18
add_via -net VSS -pt {7.974 9.990} -via V2_W18
add_via -net VSS -pt {7.974 10.530} -via V2_W18
add_via -net VSS -pt {7.974 11.070} -via V2_W18
add_via -net VSS -pt {7.974 11.610} -via V2_W18
add_via -net VSS -pt {7.974 12.150} -via V2_W18
add_via -net VSS -pt {7.974 12.690} -via V2_W18
add_via -net VSS -pt {7.974 13.230} -via V2_W18
add_via -net VSS -pt {7.974 13.770} -via V2_W18
add_via -net VSS -pt {7.974 14.310} -via V2_W18
add_via -net VSS -pt {7.974 14.850} -via V2_W18
add_via -net VSS -pt {7.974 15.390} -via V2_W18
add_via -net VSS -pt {7.974 15.930} -via V2_W18
add_via -net VSS -pt {7.974 16.470} -via V2_W18
add_via -net VSS -pt {7.974 17.010} -via V2_W18
add_via -net VSS -pt {7.974 17.550} -via V2_W18
add_via -net VSS -pt {7.974 18.090} -via V2_W18
add_via -net VSS -pt {7.974 18.630} -via V2_W18
add_via -net VSS -pt {7.974 19.170} -via V2_W18
add_via -net VSS -pt {7.974 19.710} -via V2_W18
add_via -net VSS -pt {7.974 20.250} -via V2_W18
add_via -net VSS -pt {7.974 20.790} -via V2_W18
add_via -net VSS -pt {7.974 21.330} -via V2_W18
add_via -net VSS -pt {7.974 21.870} -via V2_W18
add_via -net VSS -pt {7.974 22.410} -via V2_W18
add_via -net VSS -pt {7.974 22.950} -via V2_W18
add_via -net VSS -pt {7.974 23.490} -via V2_W18
add_via -net VSS -pt {7.974 24.030} -via V2_W18
add_via -net VSS -pt {8.374 0.270} -via V2_W26
add_via -net VSS -pt {8.374 0.810} -via V2_W26
add_via -net VSS -pt {8.374 1.350} -via V2_W26
add_via -net VSS -pt {8.374 1.890} -via V2_W26
add_via -net VSS -pt {8.374 2.430} -via V2_W26
add_via -net VSS -pt {8.374 2.970} -via V2_W26
add_via -net VSS -pt {8.374 3.510} -via V2_W26
add_via -net VSS -pt {8.374 4.050} -via V2_W26
add_via -net VSS -pt {8.374 4.590} -via V2_W26
add_via -net VSS -pt {8.374 5.130} -via V2_W26
add_via -net VSS -pt {8.374 5.670} -via V2_W26
add_via -net VSS -pt {8.374 6.210} -via V2_W26
add_via -net VSS -pt {8.374 6.750} -via V2_W26
add_via -net VSS -pt {8.374 7.290} -via V2_W26
add_via -net VSS -pt {8.374 7.830} -via V2_W26
add_via -net VSS -pt {8.374 8.370} -via V2_W26
add_via -net VSS -pt {8.374 8.910} -via V2_W26
add_via -net VSS -pt {8.374 9.450} -via V2_W26
add_via -net VSS -pt {8.374 9.990} -via V2_W26
add_via -net VSS -pt {8.374 10.530} -via V2_W26
add_via -net VSS -pt {8.374 11.070} -via V2_W26
add_via -net VSS -pt {8.374 11.610} -via V2_W26
add_via -net VSS -pt {8.374 12.150} -via V2_W26
add_via -net VSS -pt {8.374 12.690} -via V2_W26
add_via -net VSS -pt {8.374 13.230} -via V2_W26
add_via -net VSS -pt {8.374 13.770} -via V2_W26
add_via -net VSS -pt {8.374 14.310} -via V2_W26
add_via -net VSS -pt {8.374 14.850} -via V2_W26
add_via -net VSS -pt {8.374 15.390} -via V2_W26
add_via -net VSS -pt {8.374 15.930} -via V2_W26
add_via -net VSS -pt {8.374 16.470} -via V2_W26
add_via -net VSS -pt {8.374 17.010} -via V2_W26
add_via -net VSS -pt {8.374 17.550} -via V2_W26
add_via -net VSS -pt {8.374 18.090} -via V2_W26
add_via -net VSS -pt {8.374 18.630} -via V2_W26
add_via -net VSS -pt {8.374 19.170} -via V2_W26
add_via -net VSS -pt {8.374 19.710} -via V2_W26
add_via -net VSS -pt {8.374 20.250} -via V2_W26
add_via -net VSS -pt {8.374 20.790} -via V2_W26
add_via -net VSS -pt {8.374 21.330} -via V2_W26
add_via -net VSS -pt {8.374 21.870} -via V2_W26
add_via -net VSS -pt {8.374 22.410} -via V2_W26
add_via -net VSS -pt {8.374 22.950} -via V2_W26
add_via -net VSS -pt {8.374 23.490} -via V2_W26
add_via -net VSS -pt {8.374 24.030} -via V2_W26
add_via -net VSS -pt {9.828 0.270} -via V2_W18
add_via -net VSS -pt {9.828 0.810} -via V2_W18
add_via -net VSS -pt {9.828 1.350} -via V2_W18
add_via -net VSS -pt {9.828 1.890} -via V2_W18
add_via -net VSS -pt {9.828 2.430} -via V2_W18
add_via -net VSS -pt {9.828 2.970} -via V2_W18
add_via -net VSS -pt {9.828 3.510} -via V2_W18
add_via -net VSS -pt {9.828 4.050} -via V2_W18
add_via -net VSS -pt {9.828 4.590} -via V2_W18
add_via -net VSS -pt {9.828 5.130} -via V2_W18
add_via -net VSS -pt {9.828 5.670} -via V2_W18
add_via -net VSS -pt {9.828 6.210} -via V2_W18
add_via -net VSS -pt {9.828 6.750} -via V2_W18
add_via -net VSS -pt {9.828 7.290} -via V2_W18
add_via -net VSS -pt {9.828 7.830} -via V2_W18
add_via -net VSS -pt {9.828 8.370} -via V2_W18
add_via -net VSS -pt {9.828 8.910} -via V2_W18
add_via -net VSS -pt {9.828 9.450} -via V2_W18
add_via -net VSS -pt {9.828 9.990} -via V2_W18
add_via -net VSS -pt {9.828 10.530} -via V2_W18
add_via -net VSS -pt {9.828 11.070} -via V2_W18
add_via -net VSS -pt {9.828 11.610} -via V2_W18
add_via -net VSS -pt {9.828 12.150} -via V2_W18
add_via -net VSS -pt {9.828 12.690} -via V2_W18
add_via -net VSS -pt {9.828 13.230} -via V2_W18
add_via -net VSS -pt {9.828 13.770} -via V2_W18
add_via -net VSS -pt {9.828 14.310} -via V2_W18
add_via -net VSS -pt {9.828 14.850} -via V2_W18
add_via -net VSS -pt {9.828 15.390} -via V2_W18
add_via -net VSS -pt {9.828 15.930} -via V2_W18
add_via -net VSS -pt {9.828 16.470} -via V2_W18
add_via -net VSS -pt {9.828 17.010} -via V2_W18
add_via -net VSS -pt {9.828 17.550} -via V2_W18
add_via -net VSS -pt {9.828 18.090} -via V2_W18
add_via -net VSS -pt {9.828 18.630} -via V2_W18
add_via -net VSS -pt {9.828 19.170} -via V2_W18
add_via -net VSS -pt {9.828 19.710} -via V2_W18
add_via -net VSS -pt {9.828 20.250} -via V2_W18
add_via -net VSS -pt {9.828 20.790} -via V2_W18
add_via -net VSS -pt {9.828 21.330} -via V2_W18
add_via -net VSS -pt {9.828 21.870} -via V2_W18
add_via -net VSS -pt {9.828 22.410} -via V2_W18
add_via -net VSS -pt {9.828 22.950} -via V2_W18
add_via -net VSS -pt {9.828 23.490} -via V2_W18
add_via -net VSS -pt {9.828 24.030} -via V2_W18
add_via -net VSS -pt {16.848 0.270} -via V2_W18
add_via -net VSS -pt {16.848 0.810} -via V2_W18
add_via -net VSS -pt {16.848 1.350} -via V2_W18
add_via -net VSS -pt {16.848 1.890} -via V2_W18
add_via -net VSS -pt {16.848 2.430} -via V2_W18
add_via -net VSS -pt {16.848 2.970} -via V2_W18
add_via -net VSS -pt {16.848 3.510} -via V2_W18
add_via -net VSS -pt {16.848 4.050} -via V2_W18
add_via -net VSS -pt {16.848 4.590} -via V2_W18
add_via -net VSS -pt {16.848 5.130} -via V2_W18
add_via -net VSS -pt {16.848 5.670} -via V2_W18
add_via -net VSS -pt {16.848 6.210} -via V2_W18
add_via -net VSS -pt {16.848 6.750} -via V2_W18
add_via -net VSS -pt {16.848 7.290} -via V2_W18
add_via -net VSS -pt {16.848 7.830} -via V2_W18
add_via -net VSS -pt {16.848 8.370} -via V2_W18
add_via -net VSS -pt {16.848 8.910} -via V2_W18
add_via -net VSS -pt {16.848 9.450} -via V2_W18
add_via -net VSS -pt {16.848 9.990} -via V2_W18
add_via -net VSS -pt {16.848 10.530} -via V2_W18
add_via -net VSS -pt {16.848 11.070} -via V2_W18
add_via -net VSS -pt {16.848 11.610} -via V2_W18
add_via -net VSS -pt {16.848 12.150} -via V2_W18
add_via -net VSS -pt {16.848 12.690} -via V2_W18
add_via -net VSS -pt {16.848 13.230} -via V2_W18
add_via -net VSS -pt {16.848 13.770} -via V2_W18
add_via -net VSS -pt {16.848 14.310} -via V2_W18
add_via -net VSS -pt {16.848 14.850} -via V2_W18
add_via -net VSS -pt {16.848 15.390} -via V2_W18
add_via -net VSS -pt {16.848 15.930} -via V2_W18
add_via -net VSS -pt {16.848 16.470} -via V2_W18
add_via -net VSS -pt {16.848 17.010} -via V2_W18
add_via -net VSS -pt {16.848 17.550} -via V2_W18
add_via -net VSS -pt {16.848 18.090} -via V2_W18
add_via -net VSS -pt {16.848 18.630} -via V2_W18
add_via -net VSS -pt {16.848 19.170} -via V2_W18
add_via -net VSS -pt {16.848 19.710} -via V2_W18
add_via -net VSS -pt {16.848 20.250} -via V2_W18
add_via -net VSS -pt {16.848 20.790} -via V2_W18
add_via -net VSS -pt {16.848 21.330} -via V2_W18
add_via -net VSS -pt {16.848 21.870} -via V2_W18
add_via -net VSS -pt {16.848 22.410} -via V2_W18
add_via -net VSS -pt {16.848 22.950} -via V2_W18
add_via -net VSS -pt {16.848 23.490} -via V2_W18
add_via -net VSS -pt {16.848 24.030} -via V2_W18

setAnalysisMode -analysisType onChipVariation -cppr both

place_design
set_interactive_constraint_modes [all_constraint_modes]
set_sense -stop_propagation [get_pins u_phase_*/A]
set_interactive_constraint_modes {}
create_ccopt_clock_tree_spec
ccopt_design -cts
timeDesign -postCTS
optDesign -postCTS
sroute -connect corePin
routeDesign

addFiller -cell {DECAPx10_ASAP7_75t_R  } -prefix FILLER_DECAP_
addFiller -cell {DECAPx6_ASAP7_75t_R   } -prefix FILLER_DECAP_
addFiller -cell {DECAPx4_ASAP7_75t_R  } -prefix FILLER_DECAP_
addFiller -cell {TAPCELL_ASAP7_75t_R } -prefix FILLER_TAP_
addFiller -cell {FILLER_ASAP7_75t_R FILLERxp5_ASAP7_75t_R } -prefix FILLER_

streamOut ctrl_decode.gds -mapFile /home/user1/Desktop/OpenFinRAM/build/tech/TechLib/asap7_fromAPR.layermap -libName DesignLib -merge { /home/user1/Desktop/OpenFinRAM/build/tech/gds/asap7sc7p5t_28_R_220121a.gds } -uniquifyCellNames -dieAreaAsBoundary -units 4000 -mode ALL
saveNetlist netlist_for_lvs.v -phys -excludeCellInst {FILLERxp5_ASAP7_75t_R FILLER_ASAP7_75t_R TAPCELL_ASAP7_75t_R TAPCELL_WITH_FILLER_ASAP7_75t_R} -excludeLeafCell

exit
