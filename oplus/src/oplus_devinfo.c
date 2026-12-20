// SPDX-License-Identifier: GPL-2.0-only
/*
 * /proc/devinfo for ColorOS on the Xiaomi 12 Pro (zeus).
 *
 * ColorOS reads OnePlus's device info files. Its performance HAL reads
 * /proc/devinfo/ufs, and its storage service fails on every screen on/off
 * without it. On OnePlus phones, OnePlus's device_info driver makes the folder
 * and their UFS module adds the storage files. Both need OnePlus's boards and
 * bootloader, so this module makes the same files, in the same format, from the
 * UFS device this kernel already found:
 *
 *   ufs             Device version: product name, Device manufacture: vendor
 *   ufs_version     Device version: firmware revision, Device manufacture: vendor
 *   ufsplus_status  HPB status and TW (WriteBooster) status
 *
 * Strings are the UFS device's own SCSI INQUIRY fields, padding included, as on
 * OnePlus phones.
 */
#define pr_fmt(fmt) "oplus_devinfo: " fmt

#include <linux/module.h>
#include <linux/of.h>
#include <linux/of_platform.h>
#include <linux/platform_device.h>
#include <linux/proc_fs.h>
#include <linux/seq_file.h>
#include <scsi/scsi_device.h>
#include <ufs/ufshcd.h>

struct devinfo {
	char version[32];
	char manufacture[32];
};

static struct proc_dir_entry *devinfo_dir;
static struct devinfo ufs_info, ufs_version_info;
static int hpb_status, tw_status;

static int devinfo_show(struct seq_file *s, void *v)
{
	struct devinfo *info = s->private;

	seq_printf(s, "Device version:\t\t%s\n", info->version);
	seq_printf(s, "Device manufacture:\t\t%s\n", info->manufacture);
	return 0;
}

static int ufsplus_show(struct seq_file *s, void *v)
{
	seq_printf(s, "HPB status: %d\n", hpb_status);
	seq_printf(s, "TW status: %d\n", tw_status);
	return 0;
}

/* The UFS host is the platform device of the enabled "qcom,ufshc" node. */
static struct ufs_hba *find_ufs_host(void)
{
	struct device_node *np;
	struct platform_device *pdev;
	struct ufs_hba *hba = NULL;

	for_each_compatible_node(np, NULL, "qcom,ufshc") {
		if (!of_device_is_available(np))
			continue;
		pdev = of_find_device_by_node(np);
		if (!pdev)
			continue;
		hba = platform_get_drvdata(pdev);
		put_device(&pdev->dev);
		if (hba) {
			of_node_put(np);
			break;
		}
	}
	return hba;
}

static int __init oplus_devinfo_init(void)
{
	struct ufs_hba *hba = find_ufs_host();
	struct scsi_device *sdev = hba ? hba->ufs_device_wlun : NULL;

	/* Loaded from vendor_dlkm, so UFS is always up by now. */
	if (!sdev) {
		pr_err("UFS device not found\n");
		return -ENODEV;
	}

	snprintf(ufs_info.version, sizeof(ufs_info.version), "%.16s", sdev->model);
	snprintf(ufs_info.manufacture, sizeof(ufs_info.manufacture), "%.8s", sdev->vendor);
	snprintf(ufs_version_info.version, sizeof(ufs_version_info.version), "%.4s", sdev->rev);
	memcpy(ufs_version_info.manufacture, ufs_info.manufacture, sizeof(ufs_info.manufacture));
	tw_status = ufshcd_is_wb_allowed(hba);

	devinfo_dir = proc_mkdir("devinfo", NULL);
	if (!devinfo_dir)
		return -ENOMEM;
	if (!proc_create_single_data("ufs", 0444, devinfo_dir, devinfo_show, &ufs_info) ||
	    !proc_create_single_data("ufs_version", 0444, devinfo_dir, devinfo_show,
				     &ufs_version_info) ||
	    !proc_create_single("ufsplus_status", 0444, devinfo_dir, ufsplus_show)) {
		proc_remove(devinfo_dir);
		return -ENOMEM;
	}

	pr_info("ufs: %s %s, firmware %s\n", ufs_info.manufacture, ufs_info.version,
		ufs_version_info.version);
	return 0;
}

static void __exit oplus_devinfo_exit(void)
{
	proc_remove(devinfo_dir);
}

module_init(oplus_devinfo_init);
module_exit(oplus_devinfo_exit);
MODULE_DESCRIPTION("OnePlus-style /proc/devinfo for ColorOS");
MODULE_LICENSE("GPL");
